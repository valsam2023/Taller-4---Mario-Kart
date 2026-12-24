// Base de datos SQLite local. Es la FUENTE DE VERDAD de la app: la pantalla siempre
// lee de aquí, aunque no haya internet (offline-first). El servidor es solo un destino
// de sincronización.

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  static const _version = 1;

  /// Abre (y crea si hace falta) la base. En las pruebas se pasa `inMemoryDatabasePath`.
  static Future<Database> open({String? path, bool singleInstance = true}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), 'nieve_veloz.db');
    return openDatabase(
      dbPath,
      version: _version,
      singleInstance: singleInstance, // las pruebas pasan false para que cada una tenga su propia base en memoria
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        // Cada vuelta nace 'pending' con su UUID; el servidor decide el resto.
        await db.execute('''
          CREATE TABLE laps (
            id TEXT PRIMARY KEY,
            pilot_id TEXT NOT NULL,
            track_id TEXT NOT NULL,
            lap_ms INTEGER NOT NULL,
            recorded_at TEXT NOT NULL,
            sync_status TEXT NOT NULL DEFAULT 'pending'
              CHECK (sync_status IN ('pending','synced','rejected')),
            reject_code TEXT,
            reject_reason TEXT,
            synced_at TEXT
          )''');
        await db.execute('CREATE INDEX laps_status_idx ON laps (sync_status)');
        await db.execute('CREATE INDEX laps_track_idx ON laps (track_id, pilot_id, lap_ms)');
        // Copia local de la tabla de posiciones del servidor.
        await db.execute('''
          CREATE TABLE leaderboard_cache (
            track_id TEXT NOT NULL,
            pilot_id TEXT NOT NULL,
            rank INTEGER NOT NULL,
            best_lap_ms INTEGER NOT NULL,
            points INTEGER NOT NULL,
            laps_count INTEGER NOT NULL,
            updated_at TEXT NOT NULL,
            PRIMARY KEY (track_id, pilot_id)
          )''');
        // Cursor por circuito: última hora DEL SERVIDOR recibida (nunca la del celular).
        await db.execute('''
          CREATE TABLE sync_state (
            track_id TEXT PRIMARY KEY,
            last_server_time TEXT
          )''');
      },
    );
  }
}
