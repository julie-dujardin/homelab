#!/bin/zsh -f
# Keeps CodeArtifact credentials fresh: uv's in ~/.netrc, npm's in ~/.npmrc, and AWS_CODEARTIFACT_TOKEN (docker
# builds) in $ENV_FILE, which shells reload whenever it changes.
# Run by ~/.zshrc for each new terminal and by ~/Library/LaunchAgents/local.ensure-codeartifact.plist
# at login, every 30 min and on wake.
#
# Usage: ensure-codeartifact.sh [--auto] [--force] [--renew]
#   --auto   unattended run: skips the SSO login for SSO_RETRY_HOURS after a failed one, and never waits on the lock
#   --force  refresh even when the cached token is still valid
#   --renew  also renew a still-valid token while the SSO session lasts (never logging in for it), so the last
#            token fetched before the session ends outlives it by ~12h. Used by the LaunchAgent.
# ~/.zshrc wraps this script in a same-named function adding --clear, which hides the credentials from uv in that shell.
# The AWS profile, domain and portal come from $CONFIG_FILE (see config.example).

setopt pipe_fail
zmodload zsh/datetime zsh/system
zmodload -F zsh/stat b:zstat
umask 077

CONFIG_FILE=$HOME/.config/codeartifact/config
NETRC_FILE=$HOME/.netrc
CACHE_DIR=$HOME/.cache/codeartifact
ENV_FILE=$CACHE_DIR/env.sh
LOCK_FILE=$CACHE_DIR/lock
AWS_ERROR_FILE=$CACHE_DIR/last-aws-error
SSO_FAILED_MARKER=$CACHE_DIR/sso-login-failed
NPM_FAILED_MARKER=$CACHE_DIR/npm-login-failed
REFRESH_MARGIN_SECONDS=3600
SSO_LOGIN_TIMEOUT_SECONDS=120
SSO_RETRY_HOURS=8
SSO_PORTAL_WAIT_SECONDS=10

# launchd starts jobs with a bare PATH, and `aws codeartifact login --tool npm` shells out to npm.
path=(/opt/homebrew/bin $HOME/.n/bin $path)

log() {
  print -u2 -r -- "ensure-codeartifact: $1"
}

# Off a terminal (launchd), also posts a macOS notification.
alert() {
  log $1
  [[ -t 2 ]] || osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "CodeArtifact"' \
    -e 'end run' $1
}

# Sourced as code, so it must be yours and writable only by you.
load_config() {
  local uid mode var
  if ! zstat -A uid +uid $CONFIG_FILE 2>/dev/null; then
    alert "$CONFIG_FILE is missing: copy config.example there and fill it in"
    return 1
  fi
  zstat -A mode +mode $CONFIG_FILE
  if (( uid != UID || mode & 8#022 )); then
    alert "$CONFIG_FILE must be owned by you and writable only by you (chmod 600)"
    return 1
  fi
  source $CONFIG_FILE || return 1
  for var in PROFILE REGION DOMAIN DOMAIN_OWNER NPM_REPOSITORY SSO_PORTAL_URL; do
    if [[ -z ${(P)var} ]]; then
      alert "$var is not set in $CONFIG_FILE"
      return 1
    fi
  done
  CODEARTIFACT_HOST=$DOMAIN-$DOMAIN_OWNER.d.codeartifact.$REGION.amazonaws.com
}

token_is_fresh() {
  [[ -r $ENV_FILE ]] && source $ENV_FILE \
    && (( CODEARTIFACT_TOKEN_EXPIRY - EPOCHSECONDS > REFRESH_MARGIN_SECONDS ))
}

# Sets $token and $token_expiry (epoch seconds).
fetch_token() {
  local expiration
  aws codeartifact get-authorization-token --profile $PROFILE --region $REGION --domain $DOMAIN \
    --domain-owner $DOMAIN_OWNER --query '[authorizationToken, expiration]' --output text 2>$AWS_ERROR_FILE \
    | read -r token expiration || return 1
  # strftime -r needs the UTC offset without its colon: +01:00 -> +0100
  strftime -r -s token_expiry '%Y-%m-%dT%H:%M:%S%z' "${expiration[1,-4]}${expiration[-2,-1]}"
}

# Captive-portal Wi-Fi shows up as SSL validation failures.
is_network_error() {
  grep -q -e 'Could not connect to the endpoint URL' -e 'timeout on endpoint URL' -e 'Connection was closed' \
    -e 'SSL validation failed' -e 'Failed to connect to proxy URL' $AWS_ERROR_FILE
}

sso_login_failed_recently() {
  local mtime
  zstat -A mtime +mtime $SSO_FAILED_MARKER 2>/dev/null && (( EPOCHSECONDS - mtime < SSO_RETRY_HOURS * 3600 ))
}

# Args:
#   $1: true to wait for Enter after opening the portal (when it asks you to sign in), false for a fixed delay.
sso_login() {
  local wait_for_enter=$1
  setopt local_traps
  # Ctrl-C counts as a failed login, so the next new shell doesn't reopen the browser.
  trap 'touch $SSO_FAILED_MARKER; exit 130' INT
  # Loading the portal renews the browser's IdP session, which an SSO login started alongside it fails without.
  open $SSO_PORTAL_URL || return 1
  if $wait_for_enter; then
    log "opened the AWS access portal: sign in if asked, then press Enter once it shows your accounts"
    read -r || return 1
  else
    log "opened the AWS access portal, logging in to AWS SSO in ${SSO_PORTAL_WAIT_SECONDS}s..."
    sleep $SSO_PORTAL_WAIT_SECONDS || return 1
  fi
  log "logging in to AWS SSO, approve the request in your browser..."
  # The timeout keeps an unanswered login from holding the lock; perl's alarm survives the exec.
  perl -e 'alarm shift; exec @ARGV' $SSO_LOGIN_TIMEOUT_SECONDS aws sso login --profile $PROFILE >&2
}

# uv reads ~/.netrc on every run, so processes started before a refresh (IDEs, agents) still get the current token.
write_netrc() {
  local tmp=$NETRC_FILE.$$
  {
    [[ -r $NETRC_FILE ]] && grep -vF "machine $CODEARTIFACT_HOST " $NETRC_FILE
    print -r -- "machine $CODEARTIFACT_HOST login aws password $token"
  } >$tmp && mv $tmp $NETRC_FILE
}

write_env() {
  local tmp=$ENV_FILE.$$
  cat >$tmp <<EOF
# uv prefers these over ~/.netrc, and exported copies go stale. Not last: it fails when nothing matches.
unset -m 'UV_INDEX_*_(USERNAME|PASSWORD)'
export AWS_CODEARTIFACT_TOKEN='$token'
export CODEARTIFACT_TOKEN_EXPIRY=$token_expiry
EOF
  # Shells source this file on every change, so it must never be seen half-written.
  mv $tmp $ENV_FILE
}

# Renewals retry every 30 min, so a failure streak only notifies once.
npm_login() {
  if aws codeartifact login --tool npm --profile $PROFILE --region $REGION --domain $DOMAIN \
    --domain-owner $DOMAIN_OWNER --repository $NPM_REPOSITORY >/dev/null 2>$AWS_ERROR_FILE; then
    rm -f $NPM_FAILED_MARKER
    return 0
  fi
  if [[ -e $NPM_FAILED_MARKER ]]; then
    log "npm login failed: $(<$AWS_ERROR_FILE)"
  else
    touch $NPM_FAILED_MARKER
    alert "npm login failed: $(<$AWS_ERROR_FILE)"
  fi
  return 1
}

main() {
  local auto=false force=false renew=false still_valid=false wait_for_enter=false arg lock_fd
  for arg; do
    case $arg in
      --auto) auto=true ;;
      --force) force=true ;;
      --renew) renew=true ;;
      *) print -u2 "usage: ${ZSH_ARGZERO:t} [--auto] [--force] [--renew]"; return 2 ;;
    esac
  done
  ! $auto && [[ -t 0 ]] && wait_for_enter=true

  load_config || return 1
  mkdir -p $CACHE_DIR && : >>$LOCK_FILE || return 1
  ! $force && token_is_fresh && still_valid=true
  if $still_valid && ! $renew; then
    $auto || log "token valid until $(strftime '%a %H:%M' $CODEARTIFACT_TOKEN_EXPIRY)"
    return 0
  fi

  if ! zsystem flock -t 0 -f lock_fd $LOCK_FILE 2>/dev/null; then
    if $auto; then
      log "a refresh is already running in another process"
      return 0
    fi
    log "waiting for the refresh running in another process..."
    zsystem flock -f lock_fd $LOCK_FILE || return 1
  fi
  if ! $renew && ! $force && token_is_fresh; then
    return 0
  fi

  if ! fetch_token; then
    # The session ended or AWS is unreachable: the current token covers until it nears expiry.
    $still_valid && return 0
    if is_network_error; then
      log "AWS unreachable, token not refreshed: $(<$AWS_ERROR_FILE)"
      return 1
    fi
    if $auto && sso_login_failed_recently; then
      log "token expired and the AWS SSO login failed earlier: run ensure-codeartifact.sh"
      return 1
    fi
    if ! sso_login $wait_for_enter; then
      touch $SSO_FAILED_MARKER
      alert "AWS SSO login failed or timed out: run ensure-codeartifact.sh to log in"
      return 1
    fi
    if ! fetch_token; then
      alert "token fetch failed after SSO login: $(<$AWS_ERROR_FILE)"
      return 1
    fi
  fi
  rm -f $SSO_FAILED_MARKER
  write_netrc && write_env || return 1
  log "token refreshed, valid until $(strftime '%a %H:%M' $token_expiry)"
  npm_login
}

main "$@"
