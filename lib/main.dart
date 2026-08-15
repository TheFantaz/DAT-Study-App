import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'data/progress_repository.dart';
import 'routing/app_router.dart';
import 'ui/widgets/progress_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await ProgressRepository.openBoxes();
  runApp(const ProviderScope(child: DatStudyApp()));
}

class DatStudyApp extends StatelessWidget {
  const DatStudyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ProgressSync(
      child: MaterialApp.router(
        title: 'DAT Study',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        ),
        routerConfig: appRouter,
      ),
    );
  }
}
