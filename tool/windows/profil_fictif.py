"""Ajoute ou relit un profil fictif dans la base de Lemaire TV (essais seulement)."""

import sqlite3
import sys

action, path = sys.argv[1:3]
db = sqlite3.connect(path)
if action == "ajouter":
    print(db.execute("select sql from sqlite_master where name='playlists'").fetchone())
    now = 1767225600
    db.execute(
        "insert into playlists (id, name, type, url, username, password, created_at)"
        " values ('essai', 'Profil fictif', 'PlaylistType.xtream', 'http://exemple.invalid',"
        " 'personne', 'fictif', ?)",
        (now,),
    )
    db.commit()
else:
    row = db.execute(
        "select name, url, username, password from playlists where id='essai'"
    ).fetchone()
    ok = row == ("Profil fictif", "http://exemple.invalid", "personne", "fictif")
    print("garde" if ok else "perdu")
