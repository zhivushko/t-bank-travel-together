import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'features/auth/api_client.dart';
import 'features/auth/auth.dart';
import 'features/trips/trip_widgets.dart';
import 'features/trips/trips_repository.dart';
import 'features/trips/trips_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(TravelApp(links: AppLinks().uriLinkStream));
}

class TravelApp extends StatefulWidget {
  const TravelApp({super.key, this.links});

  final Stream<Uri>? links;

  @override
  State<TravelApp> createState() => _TravelAppState();
}

class _TravelAppState extends State<TravelApp> {
  static const _configuredUrl = String.fromEnvironment('API_BASE_URL');
  final _navigator = GlobalKey<NavigatorState>();
  final _invites = ValueNotifier<String?>(null);
  late final _api = ApiClient(
    _configuredUrl.isNotEmpty
        ? _configuredUrl
        : kDebugMode
        ? 'http://${Platform.isAndroid ? '10.0.2.2' : 'localhost'}:8000/api/v1'
        : 'https://t-travel.app/api/v1',
  );
  late final _auth = AuthRepository(_api);
  late final _trips = TripsRepository(_api);
  StreamSubscription<Uri>? _links;
  Traveller? _user;
  Object? _restoreError;
  bool _restoring = true;
  Future<void>? _endingSession;

  @override
  void initState() {
    super.initState();
    _links = widget.links?.listen(
      (uri) {
        final code = inviteCodeFrom(uri.toString());
        if (code != null) _invites.value = code;
      },
      onError: (Object error, StackTrace stack) {
        debugPrint(
          'Не удалось получить ссылку-приглашение: ${error.runtimeType}',
        );
      },
    );
    _restore();
  }

  Future<void> _restore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    try {
      final user = await _auth.restore();
      if (mounted && user != null) _startSession(user);
    } on ApiException catch (error) {
      if (error.status == 401) {
        try {
          await _auth.logout();
        } catch (storageError) {
          if (mounted) setState(() => _restoreError = storageError);
        }
      } else if (mounted) {
        setState(() => _restoreError = error);
      }
    } catch (error) {
      if (mounted) setState(() => _restoreError = error);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _login(String phone, String name) async {
    final user = await _auth.login(phone, name);
    if (!mounted) return;
    _startSession(user);
  }

  void _startSession(Traveller user) {
    _api.onUnauthorized = () => unawaited(_expireSession());
    setState(() => _user = user);
  }

  Future<void> _expireSession() async {
    try {
      await _logout();
    } catch (error) {
      if (!mounted) return;
      _showLogin();
      setState(() => _restoreError = error);
    }
  }

  Future<void> _logout() => _endingSession ??= _endSession();

  Future<void> _endSession() async {
    try {
      await _auth.logout();
      if (mounted) _showLogin();
    } finally {
      _endingSession = null;
    }
  }

  void _showLogin() {
    _api.onUnauthorized = null;
    _api.token = null;
    _navigator.currentState?.popUntil((route) => route.isFirst);
    setState(() => _user = null);
  }

  @override
  void dispose() {
    _links?.cancel();
    _invites.dispose();
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return MaterialApp(
      navigatorKey: _navigator,
      title: 'Путешествуем вместе',
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFFDD2D)),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: _restoring
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _restoreError != null
          ? Scaffold(body: LoadError(_restoreError, _restore))
          : user == null
          ? LoginScreen(login: _login)
          : TripsScreen(
              repository: _trips,
              user: user,
              logout: _logout,
              invites: _invites,
            ),
    );
  }
}
