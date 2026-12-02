import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/app.dart';
import 'app/model.dart';
import 'core/catalog.dart';
import 'core/repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const Bootstrap());
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  late Future<AppModel> start = open();
  Future<AppModel> open() async {
    final model = AppModel(await Catalog.load(), await SqlRepository.open());
    await model.load();
    return model;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: start,
    builder: (c, value) {
      if (value.data case final model?) return VardiApp(model: model);
      return MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (value.hasError) ...[
                    const Text(
                      'Vardi could not open your data. Your saved files are safe.',
                    ),
                    FilledButton(
                      onPressed: () => setState(() => start = open()),
                      child: const Text('Try again'),
                    ),
                  ] else ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    const Text('Opening VARDI'),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
