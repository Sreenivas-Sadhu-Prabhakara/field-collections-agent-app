import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/book_repository.dart';
import 'data/book_store.dart';
import 'data/device.dart';
import 'ui/app_scope.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  BookRepository repo;
  try {
    repo = BookRepository(await SharedPreferences.getInstance());
  } on Exception {
    // The app still opens and says every save failed, rather than pretending.
    repo = BookRepository.unavailable();
  }
  runApp(FieldCollectionsApp(store: BookStore(repo), device: RealDevice()));
}

class FieldCollectionsApp extends StatelessWidget {
  const FieldCollectionsApp({required this.store, required this.device, super.key});
  final BookStore store;
  final Device device;

  @override
  Widget build(BuildContext context) => StoreScope(
    notifier: store,
    device: device,
    child: MaterialApp(
      title: 'Field Collections',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Shell(),
    ),
  );
}
