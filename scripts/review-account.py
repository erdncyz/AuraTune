#!/usr/bin/env python3
"""Creates the two App Review accounts in Firebase, makes them friends and adds the
first one to the review details of the newest App Store version.

The password is typed here and is only sent to Firebase and App Store Connect.
Running it again with the same e-mails and password is safe.
Set FIREBASE_AUTH_EMULATOR_HOST and FIRESTORE_EMULATOR_HOST to try it locally.
"""
import getpass, json, os, plistlib, subprocess, sys, time, urllib.error, urllib.request
from pathlib import Path

APP = "6763359497"
ROOT = Path(__file__).resolve().parent.parent
CONFIG = plistlib.loads((ROOT / "GoogleService-Info.plist").read_bytes())
AUTH_EMULATOR = os.environ.get("FIREBASE_AUTH_EMULATOR_HOST")
STORE_EMULATOR = os.environ.get("FIRESTORE_EMULATOR_HOST")
if bool(AUTH_EMULATOR) != bool(STORE_EMULATOR):
    sys.exit("Set both emulator hosts or neither.")
AUTH = (f"http://{AUTH_EMULATOR}/" if AUTH_EMULATOR else "https://") + "identitytoolkit.googleapis.com/v1/accounts"
STORE = f"http://{STORE_EMULATOR}" if STORE_EMULATOR else "https://firestore.googleapis.com"
DOCUMENTS = f"projects/{CONFIG['PROJECT_ID']}/databases/(default)/documents"


class Refused(Exception):
    pass


def call(url, body=None, token=None):
    headers = {"Content-Type": "application/json", "X-Ios-Bundle-Identifier": CONFIG["BUNDLE_ID"]}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    data = None if body is None else json.dumps(body).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(url, data, headers), timeout=30) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as error:
        text = error.read().decode()
        try:
            raise Refused(json.loads(text)["error"]["message"]) from None
        except (ValueError, KeyError, TypeError):
            raise Refused(f"HTTP {error.code}") from None


def sign_in(email, password):
    body = {"email": email, "password": password, "returnSecureToken": True}
    try:
        answer = call(f"{AUTH}:signUp?key={CONFIG['API_KEY']}", body)
    except Refused as error:
        if "EMAIL_EXISTS" not in str(error):
            raise
        answer = call(f"{AUTH}:signInWithPassword?key={CONFIG['API_KEY']}", body)
    return answer["localId"], answer["idToken"]


def value(item):
    if isinstance(item, list):
        return {"arrayValue": {"values": [value(x) for x in item]}}
    if isinstance(item, tuple):
        return {"timestampValue": item[0]}
    return {"stringValue": item}


def write(path, fields, now=None, mask=None):
    result = {"update": {"name": f"{DOCUMENTS}/{path}", "fields": {k: value(v) for k, v in fields.items()}}}
    if mask:
        result["updateMask"] = {"fieldPaths": mask}
    if now:
        result["updateTransforms"] = [{"fieldPath": now, "setToServerValue": "REQUEST_TIME"}]
    return result


def commit(token, *writes):
    call(f"{STORE}/v1/{DOCUMENTS}:commit", {"writes": list(writes)}, token)


def exists(token, path):
    try:
        return call(f"{STORE}/v1/{DOCUMENTS}/{path}", token=token)
    except Refused:
        return None


def set_up(email, password, name, username):
    uid, token = sign_in(email, password)
    commit(token, write(f"profiles/{uid}", {
        "name": name, "genres": ["Pop", "Rock"], "platform": "Apple Music",
        "song_language": "random", "wake_up_time": ("2026-01-01T06:00:00Z",)}))
    if not exists(token, f"social/{uid}"):
        commit(token, write(f"usernames/{username}", {"uid": uid}),
               write(f"social/{uid}", {"username": username, "name": name}))
    print(f"Hazır: {name} (@{username})")
    return uid, token


def befriend(reviewer, friend):
    members = sorted([reviewer[0], friend[0]])
    path = f"friendships/{members[0]}_{members[1]}"
    found = exists(friend[1], path)
    if not found:
        commit(friend[1], write(path, {"members": members, "requestedBy": friend[0], "status": "pending"}, "createdAt"))
        found = exists(friend[1], path)
    if found["fields"]["status"]["stringValue"] == "pending":
        commit(reviewer[1], write(path, {"status": "accepted"}, "acceptedAt", ["status"]))
    print("Hazır: arkadaşlık")


def nudge(sender, receiver, kind, **song):
    slot = int(time.time() * 1000) // 900_000
    try:
        commit(sender[1], write(f"nudges/{sender[0]}_{receiver[0]}_{kind}_{slot}",
                                {"from": sender[0], "to": receiver[0], "kind": kind, **song}, "createdAt"))
    except Refused as error:
        print(f"Örnek gönderim atlandı ({kind}): {error}")


def add_to_review(email, password):
    def asc(*arguments):
        done = subprocess.run(["asc", *arguments, "--output", "json"], capture_output=True, text=True,
                              env={**os.environ, "REVIEW_PASSWORD": password})
        if done.returncode:
            sys.exit(f"asc {arguments[0]} {arguments[1]}: {done.stderr.strip()[-400:]}")
        return json.loads(done.stdout)

    versions = asc("versions", "list", "--app", APP)["data"]
    version = max(versions, key=lambda v: v["attributes"]["createdDate"])
    detail = asc("review", "details-for-version", "--version-id", version["id"])["data"]["id"]
    asc("review", "details-update", "--id", detail, "--demo-account-required=true",
        "--demo-account-name", email, "--demo-account-password", "@env:REVIEW_PASSWORD")
    print(f"Hazır: {version['attributes']['versionString']} sürümünün inceleme bilgileri")


def main():
    first = input("1. hesabın e-postası (Apple bununla girecek): ").strip()
    second = input("2. hesabın e-postası (arkadaşı): ").strip()
    if not first or not second or first.lower() == second.lower():
        sys.exit("İki farklı e-posta gerekli.")
    ask = getpass.getpass if sys.stdin.isatty() else lambda _: input()
    password = ask("İkisi için şifre (en az 6 karakter, görünmez): ")
    if len(password) < 6:
        sys.exit("Şifre en az 6 karakter olmalı.")
    reviewer = set_up(first, password, "App Review", "aura_review")
    friend = set_up(second, password, "Aura Friend", "aura_friend")
    befriend(reviewer, friend)
    nudge(friend, reviewer, "water")
    nudge(friend, reviewer, "song", title="Here Comes the Sun", artist="The Beatles")
    if not AUTH_EMULATOR:
        add_to_review(first, password)
    print("Tamam.")


if __name__ == "__main__":
    try:
        main()
    except Refused as error:
        sys.exit(f"Firebase kabul etmedi: {error}")
