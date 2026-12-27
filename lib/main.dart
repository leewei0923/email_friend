import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'data/controller.dart';
import 'data/storage.dart';
import 'ui/mail_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.controller});
  final MailController? controller;
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late Future<MailController> ready;
  @override
  void initState() {
    super.initState();
    ready = initialize();
  }

  Future<MailController> initialize() async {
    if (widget.controller != null) return widget.controller!;
    final c = MailController(await LocalStore.open());
    await c.initialize();
    await c.restoreAuthorization();
    return c;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '来信',
    debugShowCheckedModeBanner: false,
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: child!,
    ),
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Microsoft YaHei',
      fontFamilyFallback: const ['PingFang SC', 'Noto Sans SC', 'sans-serif'],
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF333333),
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: Colors.white,
    ),
    home: FutureBuilder<MailController>(
      future: ready,
      builder: (context, snapshot) {
        if (snapshot.hasData) return MailApp(controller: snapshot.data!);
        return Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('无法打开本地数据库，请检查存储权限或浏览器隐私设置。'),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => setState(() => ready = initialize()),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  )
                : const CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    ),
  );
}
