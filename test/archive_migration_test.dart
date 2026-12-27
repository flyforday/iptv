import 'package:another_iptv_player/database/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('une base de la version 8 garde ses chaînes et gagne le replay', () async {
    final raw = sqlite3.openInMemory();
    var db = AppDatabase(
      NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
    );
    await db.customStatement(
      "INSERT INTO live_streams (stream_id, name, stream_icon, category_id, "
      "epg_channel_id, playlist_id) VALUES ('1','A','','c','','p'), "
      "('2','B','','c','','p'), ('1','C','','c','','autre')",
    );
    await db.close();
    // Remet la base dans l'état d'une app sans replay.
    raw.execute('ALTER TABLE live_streams DROP COLUMN archive_days');
    raw.execute('PRAGMA user_version = 8');

    db = AppDatabase(NativeDatabase.opened(raw));
    expect(await db.getLiveStreams('p'), hasLength(2));
    expect(await db.hasUnknownArchiveDays('p'), isTrue);

    await db.updateArchiveDays('p', {'1': 7, '2': 0});
    expect(await db.hasUnknownArchiveDays('p'), isFalse);
    expect((await db.findLiveStreamById('1', 'p'))!.archiveDays, 7);
    expect((await db.findLiveStreamById('2', 'p'))!.hasReplay, isFalse);
    // Les autres profils ne sont pas touchés.
    expect(await db.hasUnknownArchiveDays('autre'), isTrue);
    await db.close();
  });
}
