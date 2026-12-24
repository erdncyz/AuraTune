"""Uploads the song notes in notes.json to Firestore (collection "song_notes").

Without --upload it only checks the file and shows what it would do.

    .venv/bin/python song-notes/upload.py
    .venv/bin/python song-notes/upload.py --project auratune-99fa4 --limit 20 --upload

--project uses the Google sign-in of this computer (gcloud auth
application-default login). A service account key works too: --key FILE.
Running it again overwrites the same notes; it never deletes anything.
Songs marked "blocked" are left out: the app does not suggest them
(AuraTune/Services/UnsuitableSongs.swift).
"""
import argparse
import json
import pathlib
import sys

FOLDER = pathlib.Path(__file__).resolve().parent
BATCH = 400  # Firestore takes at most 500 writes at once.


def load():
    notes, skipped, seen = [], 0, set()
    for note in json.loads((FOLDER / "notes.json").read_text(encoding="utf-8")):
        if note.get("blocked"):
            skipped += 1
            continue
        song = f'{note["artist"]} – {note["title"]}'
        if not note.get("id") or "/" in note["id"]:
            sys.exit(f"No usable id: {song}")
        for language in ("tr", "en"):
            if not 10 <= len(note[language].strip()) <= 200:
                sys.exit(f"Odd {language} note: {song}")
        if note["id"] in seen:  # Another release of the same song; the first note stays.
            continue
        seen.add(note["id"])
        notes.append(note)
    return notes, skipped


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--key", type=pathlib.Path, help="service account key (JSON), kept outside the project")
    parser.add_argument("--project", help="Firebase project, reached with this computer's Google sign-in")
    parser.add_argument("--limit", type=int, help="only the first N notes, for a first try")
    parser.add_argument("--upload", action="store_true", help="really write to Firestore")
    options = parser.parse_args()

    notes, skipped = load()
    if options.limit is not None:
        notes = notes[: max(0, options.limit)]
    print(f"{len(notes)} notes to upload, {skipped} blocked songs left out.")
    if not options.upload:
        print("Nothing was uploaded. Add --project and --upload to write to Firestore.")
        return

    if bool(options.key) == bool(options.project):
        sys.exit("--upload needs either --project or --key.")
    project = options.project
    if options.key:
        key = options.key.expanduser().resolve()
        if FOLDER.parent in key.parents:
            sys.exit("Keep the key outside the project folder, so that it cannot be committed.")
        project = json.loads(key.read_text(encoding="utf-8"))["project_id"]
    if input(f'Write {len(notes)} notes to the project "{project}"? Type its name to go on: ').strip() != project:
        sys.exit("Stopped. Nothing was uploaded.")

    from google.cloud import firestore

    if options.key:
        database = firestore.Client.from_service_account_json(str(key))
    else:
        database = firestore.Client(project=project)
    write(database, firestore.SERVER_TIMESTAMP, notes)


def write(database, now, notes):
    collection = database.collection("song_notes")
    for start in range(0, len(notes), BATCH):
        batch = database.batch()
        for note in notes[start : start + BATCH]:
            batch.set(collection.document(note["id"]), {"tr": note["tr"], "en": note["en"], "updatedAt": now})
        batch.commit()
        print(f"{min(start + BATCH, len(notes))} of {len(notes)} written")


if __name__ == "__main__":
    main()
