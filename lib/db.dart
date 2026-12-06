import 'dart:io';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();
  late Database db;

  Future<void> init() async {
    final dbPath = join(await getDatabasesPath(), 'smart_accounting.db');
    db = await openDatabase(dbPath, version: 2, onCreate: (d, v) async {
      await _createSchema(d);
      await _seed(d);
    }, onUpgrade: (d, oldV, newV) async {
      if (oldV < 2) {
        // Version 1 was an early prototype. Preserve it as a legacy snapshot
        // and create the accounting tables without deleting the old records.
        await d.execute('CREATE TABLE IF NOT EXISTS currencies(code TEXT PRIMARY KEY,name TEXT NOT NULL,rate_to_base REAL NOT NULL DEFAULT 1)');
        await d.execute('CREATE TABLE IF NOT EXISTS accounts(id INTEGER PRIMARY KEY AUTOINCREMENT,code TEXT NOT NULL UNIQUE,name TEXT NOT NULL,type TEXT NOT NULL,parent_id INTEGER,active INTEGER NOT NULL DEFAULT 1)');
        await d.execute('CREATE TABLE IF NOT EXISTS journal_entries(id INTEGER PRIMARY KEY AUTOINCREMENT,entry_date TEXT NOT NULL,description TEXT NOT NULL,reference TEXT,created_at TEXT NOT NULL)');
        await d.execute('CREATE TABLE IF NOT EXISTS journal_lines(id INTEGER PRIMARY KEY AUTOINCREMENT,entry_id INTEGER NOT NULL,account_id INTEGER NOT NULL,currency_code TEXT NOT NULL,amount REAL NOT NULL,exchange_rate REAL NOT NULL,base_debit REAL NOT NULL DEFAULT 0,base_credit REAL NOT NULL DEFAULT 0,FOREIGN KEY(entry_id) REFERENCES journal_entries(id),FOREIGN KEY(account_id) REFERENCES accounts(id),FOREIGN KEY(currency_code) REFERENCES currencies(code))');
        await _seed(d);
      }
    }, onConfigure: (d) async {
      await d.execute('PRAGMA foreign_keys = ON');
    });
  }

  Future<void> _createSchema(DatabaseExecutor d) async {
    await d.execute('CREATE TABLE currencies(code TEXT PRIMARY KEY,name TEXT NOT NULL,rate_to_base REAL NOT NULL DEFAULT 1)');
    await d.execute('CREATE TABLE accounts(id INTEGER PRIMARY KEY AUTOINCREMENT,code TEXT NOT NULL UNIQUE,name TEXT NOT NULL,type TEXT NOT NULL,parent_id INTEGER,active INTEGER NOT NULL DEFAULT 1)');
    await d.execute('CREATE TABLE journal_entries(id INTEGER PRIMARY KEY AUTOINCREMENT,entry_date TEXT NOT NULL,description TEXT NOT NULL,reference TEXT,created_at TEXT NOT NULL)');
    await d.execute('CREATE TABLE journal_lines(id INTEGER PRIMARY KEY AUTOINCREMENT,entry_id INTEGER NOT NULL,account_id INTEGER NOT NULL,currency_code TEXT NOT NULL,amount REAL NOT NULL,exchange_rate REAL NOT NULL,base_debit REAL NOT NULL DEFAULT 0,base_credit REAL NOT NULL DEFAULT 0,FOREIGN KEY(entry_id) REFERENCES journal_entries(id),FOREIGN KEY(account_id) REFERENCES accounts(id),FOREIGN KEY(currency_code) REFERENCES currencies(code))');
  }

  Future<void> _seed(DatabaseExecutor d) async {
    await d.insert('currencies', {'code':'YER','name':'ريال يمني','rate_to_base':1}, conflictAlgorithm: ConflictAlgorithm.ignore);
    await d.insert('currencies', {'code':'USD','name':'دولار أمريكي','rate_to_base':530}, conflictAlgorithm: ConflictAlgorithm.ignore);
    await d.insert('currencies', {'code':'SAR','name':'ريال سعودي','rate_to_base':141}, conflictAlgorithm: ConflictAlgorithm.ignore);
    final defaults = [
      ['1000','الصندوق الرئيسي','أصل'],
      ['1100','البنك','أصل'],
      ['2000','الموردون','التزام'],
      ['3000','رأس المال','حقوق ملكية'],
      ['4000','الإيرادات','إيراد'],
      ['5000','المصروفات العامة','مصروف'],
    ];
    for (final a in defaults) {
      await d.insert('accounts', {'code':a[0],'name':a[1],'type':a[2]}, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<List<Map<String,Object?>>> currencies() => db.query('currencies', orderBy:'code');
  Future<List<Map<String,Object?>>> accounts() => db.query('accounts', where:'active=1', orderBy:'code');
  Future<List<Map<String,Object?>>> entries() async => db.rawQuery('''
    SELECT e.id,e.entry_date,e.description,e.reference,
           SUM(l.base_debit) debit_total,SUM(l.base_credit) credit_total
    FROM journal_entries e JOIN journal_lines l ON l.entry_id=e.id
    GROUP BY e.id ORDER BY e.id DESC
  ''');
  Future<void> addCurrency(String code,String name,double rate) async {
    await db.insert('currencies', {'code':code.toUpperCase(),'name':name,'rate_to_base':rate});
  }
  Future<void> addAccount(String code,String name,String type) async {
    await db.insert('accounts', {'code':code,'name':name,'type':type});
  }

  // Creates a balanced two-sided journal entry. Exchange rate is units of
  // base currency for one unit of the selected transaction currency.
  Future<void> addVoucher({
    required String date,
    required String description,
    required String currency,
    required double amount,
    required double rate,
    required int debitAccount,
    required int creditAccount,
    String? reference,
  }) async {
    if (amount <= 0 || rate <= 0) throw Exception('المبلغ وسعر الصرف يجب أن يكونا أكبر من صفر');
    final base = amount * rate;
    await db.transaction((txn) async {
      final entryId = await txn.insert('journal_entries', {
        'entry_date':date,
        'description':description,
        'reference':reference,
        'created_at':DateTime.now().toIso8601String(),
      });
      await txn.insert('journal_lines', {
        'entry_id':entryId,'account_id':debitAccount,'currency_code':currency,
        'amount':amount,'exchange_rate':rate,'base_debit':base,'base_credit':0,
      });
      await txn.insert('journal_lines', {
        'entry_id':entryId,'account_id':creditAccount,'currency_code':currency,
        'amount':amount,'exchange_rate':rate,'base_debit':0,'base_credit':base,
      });
    });
  }

  Future<List<Map<String,Object?>>> trialBalance() => db.rawQuery('''
    SELECT a.code,a.name,a.type,
      COALESCE(SUM(l.base_debit),0) debit,
      COALESCE(SUM(l.base_credit),0) credit
    FROM accounts a LEFT JOIN journal_lines l ON l.account_id=a.id
    WHERE a.active=1 GROUP BY a.id ORDER BY a.code
  ''');

  Future<Map<String,Object?>> totals() async {
    final r = await db.rawQuery('''
      SELECT COALESCE(SUM(base_debit),0) debit,
             COALESCE(SUM(base_credit),0) credit,
             COUNT(DISTINCT entry_id) entries
      FROM journal_lines
    ''');
    return r.first;
  }

  Future<String> backupDatabase() async {
    final dir = await getApplicationDocumentsDirectory();
    final source = await getDatabasesPath();
    final from = File(join(source,'smart_accounting.db'));
    final target = File(join(dir,'smart_accounting_backup_${DateTime.now().millisecondsSinceEpoch}.db'));
    await from.copy(target.path);
    return target.path;
  }

  Future<String> exportTrialBalanceCsv() async {
    final rows = await trialBalance();
    final dir = await getApplicationDocumentsDirectory();
    final file = File(join(dir,'trial_balance_${DateTime.now().millisecondsSinceEpoch}.csv'));
    final buffer = StringBuffer('Code,Account,Type,Debit_Base,Credit_Base\\n');
    for (final r in rows) {
      final name = (r['name'] ?? '').toString().replaceAll('"','""');
      buffer.writeln('${r['code']},"$name",${r['type']},${r['debit']},${r['credit']}');
    }
    await file.writeAsString('\\uFEFF${buffer.toString()}');
    return file.path;
  }
}
