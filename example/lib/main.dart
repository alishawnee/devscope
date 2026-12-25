import 'package:devscope/devscope.dart';
import 'package:devscope_example/debug/example_mocks.dart';
import 'package:devscope_example/setup/devscope_setup.dart';
import 'package:dio/dio.dart';
// material.dart is deprecated from Flutter 3.47; the floor is 3.44.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.com'));

void main() {
  // `lib/setup/` is what `dart run devscope:setup` writes; every call
  // below does nothing in release builds.
  configureDevScope();
  // example/mocks, served by the panel's Mocks tool once it is turned on.
  configureExampleMocks();
  addDevScopeInterceptors(dio);

  const app = ExampleApp();
  runApp(DebugKit.isEnabled ? DebugAppRestartScope(builder: () => app) : app);
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: devScopeNavigatorKey,
      navigatorObservers: devScopeNavigatorObservers(),
      builder: devScopeBuilder,
      home: Scaffold(
        appBar: AppBar(title: const Text('devscope example')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              FilledButton(
                onPressed: () => dio.get<Object?>('/'),
                child: const Text('Make a request'),
              ),
              // Mocked once the Mocks tool is on; a 404 from the real site
              // otherwise.
              OutlinedButton(
                onPressed: () => dio.get<Object?>('/v1/products'),
                child: const Text('List products (mockable)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
