import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:wallet/data/models/category.dart';
import 'package:wallet/data/models/sms_mapping.dart';
import 'package:wallet/data/models/sms_mapping_type.dart';
import 'package:wallet/data/models/sms_match_field.dart';
import 'package:wallet/data/models/sms_sync_state.dart';
import 'package:wallet/data/models/source.dart';
import 'package:wallet/data/models/transaction.dart';
import 'package:wallet/data/models/transaction_type.dart';
import 'package:wallet/presentation/screens/main_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  Hive.registerAdapter(TransactionAdapter());
  Hive.registerAdapter(CategoryAdapter());
  Hive.registerAdapter(SourceAdapter());
  Hive.registerAdapter(SourceTypeAdapter());
  Hive.registerAdapter(TransactionTypeAdapter());
  Hive.registerAdapter(SmsSyncStateAdapter());
  Hive.registerAdapter(SmsMappingAdapter());
  Hive.registerAdapter(SmsMappingTypeAdapter());
  Hive.registerAdapter(SmsMatchFieldAdapter());

  await Hive.openBox<SmsSyncState>('smsSyncState');
  await Hive.openBox<SmsMapping>('smsMappings');
  await Hive.openBox<Transaction>('transactions');
  await Hive.openBox<Category>('categories');
  await Hive.openBox<Source>('sources');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.blueGrey);

    return MaterialApp(
      title: 'Wallet',
      theme: ThemeData(
        colorScheme: scheme,
        snackBarTheme: SnackBarThemeData(
          backgroundColor: Colors.blueGrey.shade800,
          contentTextStyle: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          actionTextColor: scheme.inversePrimary,
          behavior: SnackBarBehavior.floating,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      home: const MainScreen(),
    );
  }
}
