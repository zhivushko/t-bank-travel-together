import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api_config.dart';
import 'features/auth/api_client.dart';
import 'features/auth/auth.dart';
import 'features/balances/data/balances_remote_data_source.dart';
import 'features/balances/data/balances_repository.dart';
import 'features/expenses/expenses.dart';
import 'features/notifications/data/notifications_remote_data_source.dart';
import 'features/notifications/data/notifications_repository.dart';
import 'features/notifications/data/notifications_socket_service.dart';
import 'features/trips/trip_widgets.dart';
import 'features/trips/trips_repository.dart';
import 'features/trips/trips_screen.dart';
import 'l10n/app_strings.dart';
import 'theme/travel_theme.dart';

class TravelApp extends StatefulWidget {
  const TravelApp({
    super.key,
    this.links,
    this.prefs,
    this.apiConfig,
    this.apiClient,
    this.expensesRemote,
    this.balancesRemote,
    this.notificationsRemote,
    this.notificationsSocket,
    this.networkStatus,
    this.onToggleOffline,
    this.enableDemoQuickLogin = false,
    this.serverUrl,
    this.onConfigureServerUrl,
  });

  final Stream<Uri>? links;
  final SharedPreferences? prefs;
  final ApiConfig? apiConfig;
  final ApiClient? apiClient;
  final ExpensesRemoteDataSource? expensesRemote;
  final BalancesRemoteDataSource? balancesRemote;
  final NotificationsRemoteDataSource? notificationsRemote;
  final NotificationsSocketClient? notificationsSocket;
  final NetworkStatusProvider? networkStatus;
  final VoidCallback? onToggleOffline;
  final bool enableDemoQuickLogin;
  final String? serverUrl;
  final Future<void> Function(String? url)? onConfigureServerUrl;

  @override
  State<TravelApp> createState() => _TravelAppState();
}

class _TravelAppState extends State<TravelApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _invites = ValueNotifier<String?>(null);

  late final ApiConfig _resolvedConfig =
      widget.apiConfig ??
      ApiConfig.fromRawUrl(
        ApiConfig.compileTimeRawUrl ??
            (kDebugMode
                ? 'http://${Platform.isAndroid ? '10.0.2.2' : 'localhost'}:8000/api/v1'
                : 'https://t-travel.app/api/v1'),
      );

  late final String _baseUrl = _resolvedConfig.apiBaseUrl;

  late final ApiClient _api = widget.apiClient ?? ApiClient(_baseUrl);
  late final _auth = AuthRepository(_api);
  late final _trips = TripsRepository(_api);

  ExpensesRepository? _expenses;
  BalancesRepository? _balances;
  NotificationsRepository? _notifications;

  StreamSubscription<Uri>? _links;
  Traveller? _user;
  Object? _restoreError;
  bool _restoring = true;
  Future<void>? _endingSession;

  @override
  void initState() {
    super.initState();
    _initFeatureRepositories();
    _links = widget.links?.listen(
      (uri) {
        final code = inviteCodeFrom(uri.toString());
        if (code != null) _invites.value = code;
      },
      onError: (Object error, StackTrace stack) {
        debugPrint('${error.runtimeType}');
      },
    );
    _restore();
  }

  void _initFeatureRepositories() {
    final prefs = widget.prefs;
    if (prefs != null) {
      _expenses = ExpensesRepository(
        remote:
            widget.expensesRemote ??
            HttpExpensesRemoteDataSource(
              baseUrl: _baseUrl,
              authTokenProvider: () async => _api.token,
              urlResolver: _resolvedConfig.resolveFileUrl,
            ),
        localStore: ExpensesLocalStore(prefs),
        networkStatus: widget.networkStatus,
      );
      unawaited(_expenses!.startAutoSync());
    }

    if (widget.balancesRemote != null || prefs != null) {
      _balances = BalancesRepository(
        remote:
            widget.balancesRemote ??
            HttpBalancesRemoteDataSource(
              baseUrl: _baseUrl,
              authTokenProvider: () async => _api.token,
            ),
      );
    }

    if (widget.notificationsRemote != null || prefs != null) {
      _notifications = NotificationsRepository(
        remote:
            widget.notificationsRemote ??
            HttpNotificationsRemoteDataSource(
              baseUrl: _baseUrl,
              authTokenProvider: () async => _api.token,
            ),
        socketClient:
            widget.notificationsSocket ??
            WebSocketNotificationsClient(
              wsUrl: _resolvedConfig.wsNotificationsUrl,
              authTokenProvider: () async => _api.token,
            ),
      );
    }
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

  Future<void> _demoQuickLogin() async {
    await _login('+79991234567', 'Вы');
  }

  void _startSession(Traveller user) {
    _api.onUnauthorized = () => unawaited(_expireSession());
    unawaited(_notifications?.init());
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
      await _notifications?.stop();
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
    _expenses?.dispose();
    _balances?.dispose();
    _notifications?.dispose();
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return MaterialApp(
      navigatorKey: _navigator,
      title: AppStrings.appTitle,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: buildTravelTheme(),
      home: _restoring
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _restoreError != null
          ? Scaffold(body: LoadError(_restoreError, _restore))
          : user == null
          ? LoginScreen(
              login: _login,
              onDemoLogin: widget.enableDemoQuickLogin
                  ? _demoQuickLogin
                  : null,
              serverUrl: widget.serverUrl,
              onConfigureServerUrl: widget.onConfigureServerUrl,
            )
          : TripsScreen(
              repository: _trips,
              user: user,
              logout: _logout,
              invites: _invites,
              expensesRepository: _expenses,
              balancesRepository: _balances,
              notificationsRepository: _notifications,
              onToggleOffline: widget.onToggleOffline,
            ),
    );
  }
}
