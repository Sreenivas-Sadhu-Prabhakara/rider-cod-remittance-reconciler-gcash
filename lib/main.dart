import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/book_repository.dart';
import 'data/book_store.dart';
import 'data/photo_capture.dart';
import 'ui/home_screen.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // If the phone will not give the app storage, it still opens and adds up;
  // the home screen says nothing will be kept.
  BookRepository repo;
  try {
    repo = BookRepository(await SharedPreferences.getInstance());
  } on Exception {
    repo = BookRepository.unavailable();
  }
  runApp(CodRemitApp(store: BookStore(repo, takePhoto: takePhotoWithCamera)));
}

class CodRemitApp extends StatefulWidget {
  const CodRemitApp({required this.store, super.key});

  final BookStore store;

  @override
  State<CodRemitApp> createState() => _CodRemitAppState();
}

class _CodRemitAppState extends State<CodRemitApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BookScope(
    notifier: widget.store,
    child: MaterialApp(
      title: 'COD Remit',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const HomeScreen(),
    ),
  );
}
