"""Looks whether the relay for notifications answers where every app will ask for it: docs/release.md, step 4.

    python3 scripts/phone_on_site.py <address of the relay>

It asks for the state of a link that nobody has, as the app does (Sources/PhoneRelay/PhoneRelay.swift): no redirection, and a 401 that is the relay's
own, for which it has to look into its database. Nothing is made, changed or kept there.
"""
import re
import secrets
import sys
import urllib.error
import urllib.request

from voice_on_site import NoRedirect


class Web:
    """What a person's app gets."""

    def ask(self, address, secret):
        """Status and headers, of a refusal too."""
        request = urllib.request.Request(address, headers={"User-Agent": "NotchHub", "Authorization": f"Bearer {secret}"})
        try:
            with urllib.request.build_opener(NoRedirect).open(request, timeout=45) as answer:
                return answer.status, answer.headers
        except urllib.error.HTTPError as refusal:
            with refusal:
                return refusal.code, refusal.headers


def check(address, web):
    if not re.fullmatch(r"https://[^/?#@\s]+", address):
        sys.exit(f"{address!r} is no address that an app would ask: https and a name, with nothing after it")
    try:
        status, headers = web.ask(f"{address}/phone/link", secrets.token_urlsafe(32))
    except (urllib.error.URLError, OSError) as error:
        sys.exit(f"{address}: {error}. Nobody could turn notifications on.")
    if status != 401 or headers.get("Cache-Control") != "no-store":
        sys.exit(f"{address} does not answer as the relay does, but with {status}. Nobody could turn notifications on.")
    print("the relay for notifications answers")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    check(sys.argv[1], Web())
