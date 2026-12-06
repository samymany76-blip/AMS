import 'package:flutter/material.dart';
import 'dart:io';
import 'package:intl/intl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:share_plus/share_plus.dart';
import 'db.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await AppDb.instance.init();
  runApp(const SmartAccountingApp());
}

class SmartAccountingApp extends StatelessWidget {
  const SmartAccountingApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner:false,
    title:'المحاسب الذكي',
    theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff176b63))),
    home:const Directionality(textDirection:TextDirection.rtl,child:MainShell()),
  );
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override State<MainShell> createState()=>_MainShellState();
}
class _MainShellState extends State<MainShell> {
  int index=0;
  @override Widget build(BuildContext context) {
    final pages=[const DashboardPage(),const AccountsPage(),const VouchersPage(),const ReportsPage(),const SettingsPage()];
    return Scaffold(
      appBar:AppBar(title:const Text('المحاسب الذكي'),centerTitle:true),
      body:pages[index],
      bottomNavigationBar:NavigationBar(selectedIndex:index,onDestinationSelected:(v)=>setState(()=>index=v),destinations:const [
        NavigationDestination(icon:Icon(Icons.dashboard),label:'الرئيسية'),
        NavigationDestination(icon:Icon(Icons.account_tree),label:'الحسابات'),
        NavigationDestination(icon:Icon(Icons.receipt_long),label:'القيود'),
        NavigationDestination(icon:Icon(Icons.analytics),label:'التقارير'),
        NavigationDestination(icon:Icon(Icons.settings),label:'الإعدادات'),
      ]),
    );
  }
}

class DashboardPage extends StatefulWidget { const DashboardPage({super.key}); @override State<DashboardPage> createState()=>_DashboardPageState(); }
class _DashboardPageState extends State<DashboardPage>{
  Map<String,Object?> totals={}; List<Map<String,Object?>> recent=[];
  @override void initState(){super.initState();load();}
  Future<void> load() async {totals=await AppDb.instance.totals();recent=await AppDb.instance.entries();if(mounted)setState((){});}
  @override Widget build(BuildContext context)=>RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('نظرة عامة',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    Wrap(spacing:10,runSpacing:10,children:[
      _metric('إجمالي المدين',totals['debit']??0,Colors.green),
      _metric('إجمالي الدائن',totals['credit']??0,Colors.blue),
      _metric('عدد القيود',totals['entries']??0,Colors.deepPurple),
    ]),
    const SizedBox(height:20),const Text('آخر القيود',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...recent.take(7).map((e)=>ListTile(leading:const Icon(Icons.description),title:Text('${e['description']}'),subtitle:Text('${e['entry_date']} • رقم ${e['id']}'),trailing:Text(_n(e['debit_total'])))),
    if(recent.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد قيود مسجلة بعد'))),
  ]));
}
Widget _metric(String title,Object value,Color color)=>SizedBox(width:155,child:Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title),const SizedBox(height:6),Text(_n(value),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Colors.black87))]))));
String _n(Object? v)=>NumberFormat('#,##0.##','en').format(v is num?v:0);

class AccountsPage extends StatefulWidget {const AccountsPage({super.key});@override State<AccountsPage> createState()=>_AccountsPageState();}
class _AccountsPageState extends State<AccountsPage>{
  List<Map<String,Object?>> accounts=[];List<Map<String,Object?>> currencies=[];
  @override void initState(){super.initState();load();}
  Future<void> load() async {accounts=await AppDb.instance.accounts();currencies=await AppDb.instance.currencies();if(mounted)setState((){});}
  Future<void> addAccount() async {
    final code=TextEditingController(),name=TextEditingController();String type='أصل';
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(title:const Text('إضافة حساب'),content:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:code,decoration:const InputDecoration(labelText:'رمز الحساب')),
      TextField(controller:name,decoration:const InputDecoration(labelText:'اسم الحساب')),
      DropdownButton<String>(value:type,isExpanded:true,items:['أصل','التزام','حقوق ملكية','إيراد','مصروف'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setD(()=>type=v!)),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),FilledButton(onPressed:()async{if(code.text.isNotEmpty&&name.text.isNotEmpty){await AppDb.instance.addAccount(code.text,name.text,type);if(ctx.mounted)Navigator.pop(ctx);}},child:const Text('إضافة'))])));
    await load();
  }
  Future<void> addCurrency() async {
    final code=TextEditingController(),name=TextEditingController(),rate=TextEditingController(text:'1');
    await showDialog(
      context:context,
      builder:(ctx)=>AlertDialog(
        title:const Text('إضافة عملة'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:code,decoration:const InputDecoration(labelText:'رمز العملة')),
          TextField(controller:name,decoration:const InputDecoration(labelText:'اسم العملة')),
          TextField(controller:rate,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعرها مقابل العملة الأساسية')),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),
          FilledButton(onPressed:()async{
            final r=double.tryParse(rate.text);
            if(code.text.isNotEmpty&&name.text.isNotEmpty&&r!=null&&r>0){
              await AppDb.instance.addCurrency(code.text,name.text,r);
              if(ctx.mounted) Navigator.pop(ctx);
            }
          },child:const Text('إضافة')),
        ],
      ),
    );
    await load();
  }
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
    Row(children:[const Expanded(child:Text('دليل الحسابات',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold))),IconButton(onPressed:addAccount,icon:const Icon(Icons.add_circle))]),
    ...accounts.map((a)=>ListTile(leading:const Icon(Icons.account_tree),title:Text('${a['name']}'),subtitle:Text('${a['code']} • ${a['type']}'))),
    const Divider(height:28),
    Row(children:[const Expanded(child:Text('العملات وأسعار الصرف',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold))),IconButton(onPressed:addCurrency,icon:const Icon(Icons.add_circle))]),
    ...currencies.map((c)=>ListTile(leading:const Icon(Icons.currency_exchange),title:Text('${c['code']} - ${c['name']}'),trailing:Text('${c['rate_to_base']}'))),
    const Padding(padding:EdgeInsets.only(top:8),child:Text('ملاحظة: العملة الأساسية الحالية YER، وسعر الصرف يعبّر عن عدد وحدات العملة الأخرى مقابل الريال اليمني الواحد.',style:TextStyle(fontSize:12,color:Colors.grey))),
  ]);
}

class VouchersPage extends StatefulWidget {const VouchersPage({super.key});@override State<VouchersPage> createState()=>_VouchersPageState();}
class _VouchersPageState extends State<VouchersPage>{
  List<Map<String,Object?>> rows=[];
  @override void initState(){super.initState();load();}
  Future<void> load() async {rows=await AppDb.instance.entries();if(mounted)setState((){});}
  Future<void> create() async {await Navigator.push(context,MaterialPageRoute(builder:(_)=>const NewVoucherPage()));await load();}
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(12),children:[
    Row(children:[const Expanded(child:Text('القيود اليومية',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold))),FilledButton.icon(onPressed:create,icon:const Icon(Icons.add),label:const Text('قيد جديد'))]),
    ...rows.map((e)=>Card(child:ListTile(
      leading:const Icon(Icons.receipt_long),
      title:Text('${e['description']}'),
      subtitle:Text('قيد رقم ${e['id']} • ${e['entry_date']}'),
      trailing:Column(
        mainAxisAlignment:MainAxisAlignment.center,
        children:[
          Text(_n(e['debit_total'])),
          const Text('قيمة القيد',style:TextStyle(fontSize:10)),
        ],
      ),
    ))),
    if(rows.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد قيود'))),
  ]);
}

class NewVoucherPage extends StatefulWidget {const NewVoucherPage({super.key});@override State<NewVoucherPage> createState()=>_NewVoucherPageState();}
class _NewVoucherPageState extends State<NewVoucherPage>{
  final desc=TextEditingController(),amount=TextEditingController(),reference=TextEditingController();
  List<Map<String,Object?>> accounts=[],currencies=[];
  int? debit,credit;String currency='YER';double rate=1;bool busy=false;
  @override void initState(){super.initState();load();}
  Future<void> load() async {accounts=await AppDb.instance.accounts();currencies=await AppDb.instance.currencies();if(mounted)setState((){if(accounts.length>=2){debit=accounts[0]['id'] as int;credit=accounts[1]['id'] as int;}if(currencies.isNotEmpty){currency=currencies.first['code'] as String;rate=(currencies.first['rate_to_base'] as num).toDouble();}});}
  Future<void> save() async {
    final value=double.tryParse(amount.text);
    if(desc.text.trim().isEmpty||value==null||value<=0||debit==null||credit==null||debit==credit){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أكمل البيانات والحسابات بشكل صحيح')));return;}
    setState(()=>busy=true);
    try{await AppDb.instance.addVoucher(date:DateTime.now().toIso8601String().substring(0,10),description:desc.text.trim(),currency:currency,amount:value,rate:rate,debitAccount:debit!,creditAccount:credit!,reference:reference.text.trim());if(mounted)Navigator.pop(context);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحفظ: $e')));}
    if(mounted)setState(()=>busy=false);
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('إنشاء قيد يومية')),body:accounts.length<2?const Center(child:Text('أضف حسابين على الأقل قبل إنشاء القيد')):ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:desc,decoration:const InputDecoration(labelText:'بيان القيد')),
    TextField(controller:reference,decoration:const InputDecoration(labelText:'رقم مرجعي (اختياري)')),
    TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'المبلغ')),
    DropdownButtonFormField<String>(
      value:currency,
      decoration:const InputDecoration(labelText:'العملة'),
      items:currencies.map((c)=>DropdownMenuItem<String>(
        value:c['code'] as String,
        child:Text('${c['code']} - ${c['name']}'),
      )).toList(),
      onChanged:(v){
        if(v!=null){
          final c=currencies.firstWhere((x)=>x['code']==v);
          setState((){
            currency=v;
            rate=(c['rate_to_base'] as num).toDouble();
          });
        }
      },
    ),
    TextFormField(initialValue:rate.toString(),keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر الصرف إلى العملة الأساسية'),onChanged:(v){rate=double.tryParse(v)??1;}),
    DropdownButtonFormField<int>(value:debit,decoration:const InputDecoration(labelText:'الحساب المدين'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text('${a['code']} - ${a['name']}'))).toList(),onChanged:(v)=>setState(()=>debit=v)),
    DropdownButtonFormField<int>(value:credit,decoration:const InputDecoration(labelText:'الحساب الدائن'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text('${a['code']} - ${a['name']}'))).toList(),onChanged:(v)=>setState(()=>credit=v)),
    const SizedBox(height:16),FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.save),label:Text(busy?'جارٍ الحفظ':'حفظ القيد المتوازن')),
    const Padding(padding:EdgeInsets.only(top:12),child:Text('ينشئ التطبيق طرفاً مديناً وطرفاً دائناً بالقيمة الأساسية نفسها لضمان التوازن المحاسبي.',style:TextStyle(fontSize:12,color:Colors.grey))),
  ]));
}

class ReportsPage extends StatefulWidget {const ReportsPage({super.key});@override State<ReportsPage> createState()=>_ReportsPageState();}
class _ReportsPageState extends State<ReportsPage>{
  List<Map<String,Object?>> rows=[];Map<String,Object?> totals={};
  @override void initState(){super.initState();load();}
  Future<void> load() async {rows=await AppDb.instance.trialBalance();totals=await AppDb.instance.totals();if(mounted)setState((){});}
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(12),children:[
    const Text('ميزان المراجعة',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    Card(child:Padding(padding:const EdgeInsets.all(12),child:Text('إجمالي المدين: ${_n(totals['debit'])}     إجمالي الدائن: ${_n(totals['credit'])}'))),
    const Row(children:[Expanded(child:Text('الحساب')),SizedBox(width:82,child:Text('مدين',textAlign:TextAlign.end)),SizedBox(width:82,child:Text('دائن',textAlign:TextAlign.end))]),
    const Divider(),
    ...rows.map((r)=>Padding(padding:const EdgeInsets.symmetric(vertical:7),child:Row(children:[
      Expanded(child:Text('${r['code']} - ${r['name']}')),
      SizedBox(width:82,child:Text(_n(r['debit']),textAlign:TextAlign.end)),
      SizedBox(width:82,child:Text(_n(r['credit']),textAlign:TextAlign.end)),
    ]))),
    if(rows.isEmpty)const Text('لا توجد بيانات لعرضها'),
  ]);
}

class SettingsPage extends StatefulWidget {const SettingsPage({super.key});@override State<SettingsPage> createState()=>_SettingsPageState();}
class _SettingsPageState extends State<SettingsPage>{
  bool busy=false;
  Future<void> runTask(bool backup) async {
    setState(()=>busy=true);
    try {
      final path=backup?await AppDb.instance.backupDatabase():await AppDb.instance.exportTrialBalanceCsv();
      await Share.shareXFiles([XFile(path)],text:backup?'نسخة احتياطية من قاعدة بيانات المحاسب الذكي':'ميزان المراجعة - المحاسب الذكي');
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تنفيذ العملية: $e')));
    }
    if(mounted)setState(()=>busy=false);
  }
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
    const Text('الإعدادات والأدوات',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('إنشاء نسخة احتياطية'),subtitle:const Text('نسخ قاعدة البيانات المحلية ومشاركتها كملف'),trailing:const Icon(Icons.chevron_left),onTap:busy?null:()=>runTask(true))),
    Card(child:ListTile(leading:const Icon(Icons.table_view),title:const Text('تصدير ميزان المراجعة CSV'),subtitle:const Text('ملف يمكن فتحه في Excel وبرامج الجداول'),trailing:const Icon(Icons.chevron_left),onTap:busy?null:()=>runTask(false))),
    if(busy)const Padding(padding:EdgeInsets.all(20),child:Center(child:CircularProgressIndicator())),
    const SizedBox(height:20),
    const Text('معلومات النسخة',style:TextStyle(fontWeight:FontWeight.bold)),
    const Text('الإصدار 0.2.0 • قاعدة بيانات محلية • العمل دون إنترنت'),
    const SizedBox(height:12),
    const Text('تنبيه: احتفظ بنسخ احتياطية في مكان آمن. هذه نسخة تطويرية أولية ويجب اختبارها ومراجعتها قبل الاعتماد عليها في المحاسبة الحقيقية.',style:TextStyle(fontSize:12,color:Colors.grey)),
  ]);
}
