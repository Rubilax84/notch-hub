#!/bin/zsh
# Gives the relay for the phone its two secrets and tells Telegram where it is: scripts/phone-secrets.sh <address of the relay> <wrangler.jsonc>
# Run it yourself, in a terminal of your own, after `wrangler deploy`, and again whenever the bot has a new token. It asks for the token alone,
# without showing it, and makes the secret of the webhook anew each time. Both go from here to wrangler and curl by standard input, and nowhere else.
# WRANGLER names the program, if it is not the one of `npx`.
set +x
set -euo pipefail
relay=${1:?where is the relay, such as https://phone.example.com} config=${2:?which wrangler.jsonc}
[[ -f $config ]] || { echo "There is no $config." >&2; exit 1; }
config=${config:A} here=${0:a:h}
wrangler=(${=WRANGLER:-npx wrangler})
# Where it runs it makes a folder ".wrangler", and one in the home folder would hide the sign-in from it.
cd "${config:h}"
export WRANGLER_SEND_METRICS=false WRANGLER_HIDE_BANNER=true

read -rs "token?Paste the bot's token and press Return (it is not shown): "; echo
[[ $token =~ '^[0-9]+:[A-Za-z0-9_-]+$' ]] || { echo "That is no token of a bot. Nothing was sent." >&2; exit 1; }
secret=$(openssl rand -hex 32)
# What wrangler says is not shown, for nobody knows that it never names what it was given.
keep() { printf '%s' "$2" | $wrangler secret put "$1" --config "$config" > /dev/null 2>&1 || { echo "Cloudflare did not take $1. Are you signed in (wrangler login)? Run it again." >&2; exit 1; }; echo "$1 is set."; }
keep BOT_TOKEN "$token"
keep WEBHOOK_SECRET "$secret"
printf '%s\n%s\n' "$token" "$secret" | "$here/phone-webhook.sh" "$relay"
