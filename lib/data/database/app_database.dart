import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final root = await getDatabasesPath();
    _database = await openDatabase(
      p.join(root, 'mediakit.db'),
      version: 4,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE projects (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '',
          projectType TEXT NOT NULL,
          coverImagePath TEXT,
          driveFolderId TEXT,
          driveFolderWebViewLink TEXT,
          driveSyncedAt TEXT,
          createdAt TEXT NOT NULL,
          updatedAt TEXT NOT NULL
        )''');
        await db.execute('''CREATE TABLE resources (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          projectId INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
          name TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '',
          category TEXT NOT NULL,
          originalFileName TEXT NOT NULL,
          fileExtension TEXT NOT NULL,
          localFilePath TEXT NOT NULL,
          fileSize INTEGER NOT NULL,
          imageWidth INTEGER,
          imageHeight INTEGER,
          driveFileId TEXT,
          driveWebViewLink TEXT,
          driveUploadedAt TEXT,
          createdAt TEXT NOT NULL,
          updatedAt TEXT NOT NULL
        )''');
        await db.execute('ALTER TABLE projects ADD COLUMN deliveryDate TEXT');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE projects ADD COLUMN deliveryDate TEXT');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE resources ADD COLUMN driveFileId TEXT');
          await db.execute(
            'ALTER TABLE resources ADD COLUMN driveWebViewLink TEXT',
          );
          await db.execute(
            'ALTER TABLE resources ADD COLUMN driveUploadedAt TEXT',
          );
        }
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE projects ADD COLUMN driveFolderId TEXT',
          );
          await db.execute(
            'ALTER TABLE projects ADD COLUMN driveFolderWebViewLink TEXT',
          );
          await db.execute(
            'ALTER TABLE projects ADD COLUMN driveSyncedAt TEXT',
          );
        }
      },
    );
    return _database!;
  }
}
