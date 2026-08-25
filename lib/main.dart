import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import 'core/providers/theme_provider.dart';
import 'features/connection/providers/connection_provider.dart';
import 'features/printer/providers/printer_provider.dart';
import 'features/home/screens/home_screen.dart';
import 'services/app_logger.dart';
import 'services/print_command_coordinator.dart';
import 'services/print_history_service.dart';
import 'services/print_settings_service.dart';

void main() {
  // Semua uncaught error tercatat ke file log rotatif (lapangan-friendly).
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    _bootstrap();
  }, AppLogger.onZoneError);
}

Future<void> _bootstrap() async {
  await AppLogger.init();
  FlutterError.onError = AppLogger.onFlutterError;
  PlatformDispatcher.instance.onError = AppLogger.onPlatformError;

  // Muat pengaturan global & riwayat sebelum UI (sinkron tersedia).
  await PrintSettingsService.instance.ensureLoaded();
  await PrintHistoryService.instance.ensureLoaded();

  runApp(const ThermalPrinterApp());
}

class ThermalPrinterApp extends StatefulWidget {
  const ThermalPrinterApp({super.key});

  @override
  State<ThermalPrinterApp> createState() => _ThermalPrinterAppState();
}

class _ThermalPrinterAppState extends State<ThermalPrinterApp> {
  // Global key agar PrintCommandCoordinator bisa akses provider
  // dari event native overlay dialog (di luar widget tree biasa).
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    PrintCommandCoordinator().init(navigatorKey: _navigatorKey);
  }

  static ThemeData _buildTheme(Brightness brightness) {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1565C0),
        brightness: brightness,
      ),
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => ConnectionProvider()),
        ChangeNotifierProxyProvider<ConnectionProvider, PrinterProvider>(
          create: (_) => PrinterProvider(),
          update: (_, connection, printer) {
            printer!.updateConnection(connection);
            return printer;
          },
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (_, themeProvider, __) => MaterialApp(
          title: 'Print Everywhere',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          themeMode: themeProvider.themeMode,
          home: const HomeScreen(),
        ),
      ),
    );
  }
}
