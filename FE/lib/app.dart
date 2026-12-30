import 'dart:async';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'core/networking/api_client.dart';
import 'core/offline/secure_offline_persistence.dart';
import 'features/auth/application/auth_controller.dart';
import 'features/auth/data/http_auth_repository.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/management/data/demo_management_repository.dart';
import 'features/management/data/management_repository.dart';
import 'features/management/data/offline_management_repository.dart';
import 'features/planning/data/planning_repository.dart';
import 'features/shell/presentation/main_shell.dart';
import 'features/profile/presentation/travel_welcome.dart';
import 'shared/widgets/async_state_view.dart';
import 'theme/app_theme.dart';

class DavelTraceApp extends StatefulWidget {
  const DavelTraceApp({
    super.key,
    this.repository,
    this.authController,
    this.themeController,
    this.initialThemeMode,
  });
  final ManagementRepository? repository;
  final AuthController? authController;
  final ThemeController? themeController;
  final ThemeMode? initialThemeMode;

  @override
  State<DavelTraceApp> createState() => _DavelTraceAppState();
}

class _DavelTraceAppState extends State<DavelTraceApp> {
  late final AppState _state;
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  AppState? _liveState;
  bool _liveStarted = false;
  AuthController? _auth;
  ApiClient? _liveApi;
  String? _offlineAccountId;
  bool _managesLiveComposition = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  AuthStatus? _previousAuthStatus;

  ThemeMode _resolveInitialThemeMode() {
    if (widget.initialThemeMode != null) return widget.initialThemeMode!;
    final themeParam = Uri.base.queryParameters['theme']?.toLowerCase();
    final toneParam = Uri.base.queryParameters['tone']?.toLowerCase();
    if (themeParam == 'dark' || toneParam == 'b') return ThemeMode.dark;
    return ThemeMode.light;
  }

  bool get _demoPreviewRequested => Uri.base.queryParameters['demo'] == '1';

  int _resolveInitialTab() {
    return switch (Uri.base.queryParameters['tab']?.toLowerCase()) {
      'map' => 1,
      'expenses' || 'spending' => 2,
      'account' || 'profile' => 3,
      _ => 0,
    };
  }

  @override
  void initState() {
    super.initState();
    _ownsThemeController = widget.themeController == null;
    _themeController =
        widget.themeController ??
        ThemeController(initialMode: _resolveInitialThemeMode());
    if (widget.initialThemeMode == null &&
        !Uri.base.queryParameters.containsKey('theme') &&
        !Uri.base.queryParameters.containsKey('tone')) {
      unawaited(_themeController.load());
    }
    _state = AppState(
      widget.repository ??
          DemoManagementRepository(roadRouteFetcher: fetchDemoRoadRoute),
    );
    _state.initialize();
    if (!_demoPreviewRequested &&
        (widget.repository == null || widget.authController != null)) {
      if (widget.authController != null) {
        _auth = widget.authController;
      } else {
        final api = ApiClient();
        _liveApi = api;
        _managesLiveComposition = true;
        _auth = AuthController(repository: HttpAuthRepository(client: api));
      }
      _auth!.addListener(_syncAuthenticatedState);
      _auth!.initialize();
    }
  }

  void _syncAuthenticatedState() {
    final status = _auth?.status;
    if (status == AuthStatus.signedOut &&
        (_previousAuthStatus == AuthStatus.authenticated ||
            _previousAuthStatus == AuthStatus.demo)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _navigatorKey.currentState?.popUntil((route) => route.isFirst);
        }
      });
    }
    _previousAuthStatus = status;
    final accountId = _auth?.account?.id;
    if (_auth?.status == AuthStatus.authenticated &&
        _managesLiveComposition &&
        accountId != null &&
        (_liveState == null || _offlineAccountId != accountId)) {
      _liveState?.dispose();
      final api = _liveApi!;
      final repository = OfflineManagementRepository(
        live: HttpManagementRepository(api),
        persistence: const SecureOfflinePersistence(),
        accountId: accountId,
      );
      final live = AppState(
        repository,
        planningRepository: HttpPlanningRepository(api),
        autoArchiveOverdueTrips: true,
      );
      _liveState = live;
      _offlineAccountId = accountId;
      _liveStarted = true;
      unawaited(live.initialize());
      if (mounted) setState(() {});
    } else if (_auth?.status != AuthStatus.authenticated &&
        _liveState != null &&
        _liveStarted) {
      final live = _liveState!;
      _liveStarted = false;
      live.clearForSignOut();
      unawaited(live.clearOfflineAccount());
      live.dispose();
      _liveState = null;
      _offlineAccountId = null;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _state.dispose();
    _liveState?.dispose();
    _auth?.removeListener(_syncAuthenticatedState);
    _auth?.dispose();
    if (_ownsThemeController) _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ThemeControllerScope(
    controller: _themeController,
    child: AnimatedBuilder(
      animation: Listenable.merge([_state, _themeController, ?_liveState]),
      builder: (context, _) => MaterialApp(
        title: 'Davel Trace',
        navigatorKey: _navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: _themeController.mode,
        home: _auth == null
            ? _Root(
                state: _state,
                initialTab: _demoPreviewRequested ? _resolveInitialTab() : 0,
                initialTripDetail:
                    _demoPreviewRequested &&
                    Uri.base.queryParameters['detail'] == '1',
              )
            : AuthGate(
                controller: _auth!,
                authenticatedChild: _liveState == null
                    ? _Root(state: _state, auth: _auth)
                    : _Root(state: _liveState!, auth: _auth, api: _liveApi),
                child: _Root(state: _state, auth: _auth),
              ),
      ),
    ),
  );
}

class _Root extends StatelessWidget {
  const _Root({
    required this.state,
    this.auth,
    this.api,
    this.initialTab = 0,
    this.initialTripDetail = false,
  });
  final AppState state;
  final AuthController? auth;
  final ApiClient? api;
  final int initialTab;
  final bool initialTripDetail;

  @override
  Widget build(BuildContext context) {
    final content = MainShell(
      state: state,
      auth: auth,
      api: api,
      initialTab: initialTab,
      initialTripDetail: initialTripDetail,
    );
    return AsyncStateView(
      loading: state.isLoading,
      error: state.profiles.isEmpty && auth?.status != AuthStatus.authenticated
          ? state.errorMessage
          : null,
      onRetry: state.refresh,
      child: _FirstProfile(
        key: ValueKey(auth?.account?.id),
        state: state,
        preview:
            auth == null &&
            Uri.base.queryParameters['demo'] == '1' &&
            Uri.base.queryParameters['onboarding'] == '1',
        authenticated: auth?.status == AuthStatus.authenticated,
        child: content,
      ),
    );
  }
}

class _FirstProfile extends StatefulWidget {
  const _FirstProfile({
    super.key,
    required this.state,
    required this.preview,
    required this.authenticated,
    required this.child,
  });
  final AppState state;
  final bool preview, authenticated;
  final Widget child;
  @override
  State<_FirstProfile> createState() => _FirstProfileState();
}

class _FirstProfileState extends State<_FirstProfile> {
  bool _done = false;
  bool _started = false;
  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (_done || !widget.authenticated && !widget.preview) return widget.child;
    if (!_started) {
      if (state.isLoading || state.errorMessage != null) return widget.child;
      if (!widget.preview && state.profiles.isNotEmpty) {
        _done = true;
        return widget.child;
      }
      _started = true;
    }
    return TravelWelcome(
      state: state,
      onDone: () => setState(() => _done = true),
    );
  }
}
