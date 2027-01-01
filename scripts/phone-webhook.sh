#!/bin/zsh
# Tells Telegram where the relay for the phone is: scripts/phone-webhook.sh https://phone.example.com
# Run it yourself, in a terminal of your own. It asks for the bot's token and for the secret of the webhook (the same one that the Worker
# has as WEBHOOK_SECRET), shows neither, and hands them to curl by its standard input, so that no list of processes and no history has them.
set +x
set -euo pipefail

relay=${1:?where is the relay, such as https://phone.example.com}
[[ $relay =~ '^https://[a-z0-9.-]+$' ]] || { echo "An address like https://phone.example.com is needed, with nothing after it." >&2; exit 1; }

telegram=https://api.telegram.org protocol='=https'
# For the test only: another port of this Mac takes Telegram's place. Never another computer.
if [[ -n ${NOTCH_PHONE_TEST_PORT:-} ]]; then
  [[ $NOTCH_PHONE_TEST_PORT =~ '^[0-9]+$' ]] || { echo "NOTCH_PHONE_TEST_PORT is a number." >&2; exit 1; }
  telegram=http://127.0.0.1:$NOTCH_PHONE_TEST_PORT protocol='=http'
fi

read -rs "token?The bot's token: "; echo
read -rs "secret?The secret of the webhook: "; echo
[[ $token =~ '^[0-9]+:[A-Za-z0-9_-]+$' ]] || { echo "That is no token of a bot. Nothing was sent." >&2; exit 1; }
[[ $secret =~ '^[A-Za-z0-9_-]+$' ]] && (( ${#secret} >= 32 && ${#secret} <= 256 )) || { echo "The secret has 32 to 256 letters, digits, _ or -. Nothing was sent." >&2; exit 1; }

# -q: no .curlrc, which could write everything down. What curl or Telegram say is not shown, for an address with the token may be in it.
# printf is a part of zsh, so it is in no list of processes, and a here-document would lie in a file for a moment.
answer=$(printf '%s\n' \
  "url = \"$telegram/bot$token/setWebhook\"" "proto = \"$protocol\"" silent "max-time = 30" \
  "data-urlencode = \"url=$relay/phone/telegram\"" "data-urlencode = \"secret_token=$secret\"" \
  'data-urlencode = "allowed_updates=[\"message\"]"' | curl -q --config - 2> /dev/null) ||
  { echo "Telegram was not reached. Nothing is known to have changed: run it again." >&2; exit 1; }

[[ $answer =~ '^\{"ok":true[,}]' ]] || { echo "Telegram refused. Is the token right, and is it the newest one?" >&2; exit 1; }
echo "Telegram now brings messages to $relay/phone/telegram. Write /help to the bot: no answer means that the Worker has another WEBHOOK_SECRET."
