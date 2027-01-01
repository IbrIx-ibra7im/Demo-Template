import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app.dart';
import '../config/app_config.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../services/web_speech_bridge.dart';
import 'account_screen.dart';
import 'bag_screen.dart';
import 'notifications_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _downloadChannel = MethodChannel(AppConfig.downloadsMethodChannel);

  late final WebViewController _controller;
  late final WebSpeechBridge _speechBridge;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Timer? _notificationsTimer;
  Timer? _splashTimeoutTimer;
  Timer? _startupChecksTimer;
  bool _isLoading = true;
  bool _showSplashOverlay = true;
  bool _isOffline = false;
  bool _hasLoadError = false;
  bool _hasEverLoaded = false;
  String? _lastLoadError;
  String? _failedUrl;
  bool _canGoBack = false;
  bool _siteRequested = false;
  int _selectedTabIndex = 0;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = WebViewController();
    _speechBridge = WebSpeechBridge(_controller);
    unawaited(_initWebView());
    if (!kIsWeb) {
      // Never keep the user stuck on the splash overlay on slow third-party assets.
      _splashTimeoutTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && _showSplashOverlay) {
          setState(_dismissSplashOverlay);
        }
      });
    } else {
      _showSplashOverlay = false;
      _isLoading = false;
    }
    _watchConnectivity();
    // Defer background update & notification requests so WebView loads first.
    _startupChecksTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      if (AppConfig.enableUpdates) {
        unawaited(_runStartupUpdateCheck());
      }
      if (AppConfig.enableNotifications) {
        unawaited(_handleNotificationIntent());
        unawaited(_checkNotifications());
      }
    });
    if (AppConfig.enableNotifications) {
      _notificationsTimer = Timer.periodic(
        AppConfig.notificationsCheckInterval,
        (_) => unawaited(_checkNotifications()),
      );
    }
  }

  Future<void> _initWebView() async {
    try {
      if (!kIsWeb) {
        await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
        await _controller.setBackgroundColor(AppConfig.surfaceColor);
        await _speechBridge.attach();
        await _controller.setNavigationDelegate(
          NavigationDelegate(
            onProgress: (progress) {
              if (!mounted) return;
              if (progress >= 20 && progress <= 40) {
                unawaited(_speechBridge.injectPolyfill());
              }
              setState(() {
                _progress = progress;
                if (progress >= 65 && _showSplashOverlay) {
                  _dismissSplashOverlay();
                }
              });
            },
            onPageStarted: (url) {
              if (!mounted) return;
              // Ignore Chromium's internal error page callback right after a failure.
              if (_hasLoadError &&
                  (url.startsWith('data:') ||
                      url == 'about:blank' ||
                      url == _failedUrl)) {
                return;
              }
              unawaited(_speechBridge.injectPolyfill());
              setState(() {
                _isLoading = true;
                _hasLoadError = false;
                _lastLoadError = null;
                _failedUrl = null;
              });
            },
            onPageFinished: (url) {
              if (_hasLoadError &&
                  (url.startsWith('data:') ||
                      url == 'about:blank' ||
                      url == _failedUrl)) {
                return;
              }
              unawaited(_speechBridge.injectPolyfill());
              _pageLoaded();
            },
            onWebResourceError: (error) {
              debugPrint(
                'WebView error: code=${error.errorCode} '
                'mainFrame=${error.isForMainFrame} '
                'desc=${error.description} url=${error.url}',
              );
              if (error.isForMainFrame != true) return;
              if (_isIgnoredWebError(error)) return;
              _pageFailed(
                _friendlyWebError(error),
                error.url,
              );
            },
            onHttpError: (error) {
              final statusCode = error.response?.statusCode;
              final uri = error.request?.uri;
              debugPrint('WebView HTTP error: status=$statusCode url=$uri');
              if (statusCode == null || statusCode < 500 || uri == null) return;
              if (!_isMainSiteDocument(uri)) return;
              _pageFailed('تعذّر تحميل الصفحة (رمز $statusCode).');
            },
            onNavigationRequest: _handleNavigation,
          ),
        );
      }
      _siteRequested = true;
      await _controller.loadRequest(Uri.parse(AppConfig.websiteUrl));
    } catch (error) {
      debugPrint('WebView init failed: $error');
      _pageFailed('تعذّر تهيئة عارض الموقع.');
    }
  }

  bool _isIgnoredWebError(WebResourceError error) {
    final desc = error.description.toUpperCase();
    return desc.contains('ERR_ABORTED') ||
        error.errorCode == -999 ||
        error.errorCode == -6;
  }

  String _friendlyWebError(WebResourceError error) {
    final desc = error.description.toUpperCase();
    if (desc.contains('ERR_NAME_NOT_RESOLVED')) {
      return 'تعذّر الوصول إلى عنوان الموقع (خطأ DNS). تحقق من اتصال الإنترنت أو إعدادات DNS.';
    }
    if (desc.contains('ERR_INTERNET_DISCONNECTED')) {
      return 'لا يوجد اتصال بالإنترنت.';
    }
    if (desc.contains('ERR_CONNECTION_TIMED_OUT') ||
        desc.contains('ERR_TIMED_OUT')) {
      return 'انتهت مهلة الاتصال بالموقع. حاول مرة أخرى.';
    }
    if (desc.contains('ERR_CONNECTION_REFUSED') ||
        desc.contains('ERR_CONNECTION_RESET')) {
      return 'تعذّر الاتصال بخادم الموقع حالياً.';
    }
    return error.description;
  }

  bool _isSameSiteHost(String host) {
    final target = AppConfig.websiteHost.toLowerCase();
    final candidate = host.toLowerCase();
    return candidate == target ||
        candidate == 'www.$target' ||
        'www.$candidate' == target;
  }

  bool _isMainSiteDocument(Uri uri) {
    if (!_isSameSiteHost(uri.host)) return false;
    final path = uri.path.toLowerCase();
    const assetExtensions = [
      '.css',
      '.js',
      '.png',
      '.jpg',
      '.jpeg',
      '.webp',
      '.svg',
      '.gif',
      '.ico',
      '.woff',
      '.woff2',
      '.ttf',
      '.map',
    ];
    return !assetExtensions.any(path.endsWith);
  }

  void _dismissSplashOverlay() {
    _showSplashOverlay = false;
    _splashTimeoutTimer?.cancel();
    _splashTimeoutTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      if (AppConfig.enableNotifications) {
        unawaited(_syncNotificationsOnResume());
      }
      if (AppConfig.enableUpdates && AppConfig.forceAllUpdates) {
        unawaited(_runStartupUpdateCheck(forceFresh: false));
      }
    }
  }

  Future<void> _syncNotificationsOnResume() async {
    await NotificationService.instance.pullBackgroundShownIds();
    await NotificationService.instance.refreshSystemStatus();
    await _handleNotificationIntent();
  }

  Future<void> _handleNotificationIntent() async {
    final shouldOpen =
        await NotificationService.instance.consumeOpenNotificationsIntent();
    if (shouldOpen && mounted) {
      _openNotifications();
    }
  }

  Future<void> _runStartupUpdateCheck({bool forceFresh = true}) async {
    await UpdateService.initialize();
    if (!mounted) return;
    if (!AppConfig.forceAllUpdates &&
        !UpdateService.autoCheckEnabledNotifier.value) {
      return;
    }
    if (!forceFresh && !AppConfig.forceAllUpdates) return;
    await checkUpdate(context, bypassCache: forceFresh);
  }

  Future<void> _checkNotifications() async {
    try {
      if (NotificationService.instance.isAndroid &&
          NotificationService.instance.enabledNotifier.value) {
        await NotificationService.instance.requestPermission();
      }
      final fresh = await NotificationService.instance.fetchNotifications();
      if (!mounted || fresh.isEmpty) return;
      final latest = fresh.first;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${latest.title}: ${latest.body}', maxLines: 2, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(
            label: 'عرض',
            onPressed: _openNotifications,
          ),
        ),
      );
    } catch (_) {
      // Ignore silent background notification check errors.
    }
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
    );
  }

  void _selectTab(int index) {
    if (index == _selectedTabIndex) {
      if (index == 0 && (_isOffline || _hasLoadError || !_siteRequested)) {
        unawaited(_retry());
      }
      return;
    }
    if (index != 0) {
      unawaited(_speechBridge.stop());
    }
    setState(() => _selectedTabIndex = index);
  }

  Future<void> _watchConnectivity() async {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      _updateConnectivity,
    );
    final results = await Connectivity().checkConnectivity();
    if (!mounted) return;
    _updateConnectivity(results);
  }

  void _updateConnectivity(List<ConnectivityResult> results) {
    final connected = results.any(
      (result) => result != ConnectivityResult.none,
    );
    if (!connected) {
      // Do not hide a loaded page or block initial WebView attempt on a
      // transient false-positive from connectivity_plus.
      if (_hasEverLoaded) return;
      if (!_hasLoadError) return;
      setState(() {
        _isOffline = true;
        _isLoading = false;
        _dismissSplashOverlay();
      });
      return;
    }
    final wasOffline = _isOffline || _hasLoadError;
    if (_isOffline) {
      setState(() => _isOffline = false);
    }
    if (wasOffline || !_siteRequested) _loadSite();
  }

  NavigationDecision _handleNavigation(NavigationRequest request) {
    final rawUrl = request.url.trim();
    if (rawUrl.isEmpty ||
        rawUrl == 'about:blank' ||
        rawUrl.startsWith('#')) {
      return NavigationDecision.navigate;
    }
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return NavigationDecision.navigate;

    if (AppConfig.enableExternalDownloads &&
        request.isMainFrame &&
        _isDownloadLink(uri)) {
      unawaited(_downloadFile(uri));
      return NavigationDecision.prevent;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      if (_isSameSiteHost(uri.host) || !request.isMainFrame) {
        return NavigationDecision.navigate;
      }
      unawaited(_openExternal(uri));
      return NavigationDecision.prevent;
    }
    if (uri.scheme == 'mailto' ||
        uri.scheme == 'tel' ||
        uri.scheme == 'sms' ||
        uri.scheme == 'whatsapp') {
      unawaited(_openExternal(uri));
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  bool _isDownloadLink(Uri uri) {
    final path = uri.path.toLowerCase();
    return const [
      '.apk',
      '.pdf',
      '.zip',
      '.rar',
      '.7z',
      '.exe',
      '.dmg',
    ].any(path.endsWith);
  }

  Future<void> _downloadFile(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _downloadChannel.invokeMethod<int>('download', {
        'url': uri.toString(),
        'fileName': uri.pathSegments.isEmpty
            ? 'download'
            : uri.pathSegments.last,
      });
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(widget.strings.downloadStarted)),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              error.code == 'permission_denied'
                  ? 'يلزم السماح بالوصول إلى التخزين لتنزيل الملف.'
                  : widget.strings.downloadFailed,
            ),
          ),
        );
      }
    } on MissingPluginException {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(widget.strings.downloadFailed)),
        );
      }
    }
  }

  Future<void> _openExternal(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) _showMessage(widget.strings.openLinkFailed);
    } on PlatformException {
      if (mounted) _showMessage(widget.strings.openLinkFailed);
    }
  }

  void _pageLoaded() {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isOffline = false;
      _hasLoadError = false;
      _hasEverLoaded = true;
      _lastLoadError = null;
      _failedUrl = null;
      _dismissSplashOverlay();
    });
    _updateBackAvailability();
  }

  void _pageFailed([String? reason, String? failedUrl]) {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _hasLoadError = true;
      _lastLoadError = reason;
      _failedUrl = failedUrl;
      _dismissSplashOverlay();
    });
  }

  Future<void> _updateBackAvailability() async {
    final canGoBack = await _controller.canGoBack();
    if (mounted) setState(() => _canGoBack = canGoBack);
  }

  Future<void> _loadSite() async {
    if (!mounted) return;
    _siteRequested = true;
    setState(() {
      _isLoading = true;
      _hasLoadError = false;
      _lastLoadError = null;
      _failedUrl = null;
    });
    await _controller.loadRequest(Uri.parse(AppConfig.websiteUrl));
  }

  Future<void> _goBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      await _updateBackAvailability();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _speechBridge.dispose();
    _notificationsTimer?.cancel();
    _splashTimeoutTimer?.cancel();
    _startupChecksTimer?.cancel();
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final onHomeTab = _selectedTabIndex == 0;
    final onBagTab = _selectedTabIndex == 1;
    return PopScope(
      canPop: onHomeTab && !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!onHomeTab) {
          setState(() => _selectedTabIndex = 0);
          return;
        }
        if (_canGoBack) _goBack();
      },
      child: Scaffold(
        appBar: onBagTab
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                title: onHomeTab ? null : Text(strings.myAccount),
                actions: [
                  if (AppConfig.enableNotifications)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: Center(
                        child: ValueListenableBuilder<int>(
                          valueListenable:
                              NotificationService.instance.unreadCountNotifier,
                          builder: (context, unread, _) => _NavIconButton(
                            tooltip: strings.notifications,
                            icon: unread > 0
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_outlined,
                            badgeCount: unread,
                            onPressed: _openNotifications,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
        body: IndexedStack(
          index: _selectedTabIndex,
          children: [
            Column(
              children: [
                if (!kIsWeb && _isLoading && !_isOffline)
                  LinearProgressIndicator(
                    value: _progress > 0 && _progress < 100
                        ? _progress / 100
                        : null,
                    minHeight: 2,
                  )
                else
                  const SizedBox(height: 2),
                Expanded(
                  child: Stack(
                    children: [
                      WebViewWidget(controller: _controller),
                      if (!kIsWeb && _showSplashOverlay && !_isOffline)
                        _SplashOverlay(strings: strings, progress: _progress),
                      if (_isOffline || _hasLoadError)
                        _ConnectionPanel(
                          strings: strings,
                          errorDetail: _lastLoadError,
                          onRetry: _retry,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const BagScreen(),
            AccountScreen(strings: strings),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(color: AppConfig.borderColor, width: 1),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _selectedTabIndex,
            onDestinationSelected: _selectTab,
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home_rounded),
                label: strings.home,
              ),
              NavigationDestination(
                icon: const Icon(Icons.work_outline_rounded),
                selectedIcon: const Icon(Icons.work_rounded),
                label: strings.bag,
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline_rounded),
                selectedIcon: const Icon(Icons.person_rounded),
                label: strings.myAccount,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _retry() async {
    if (!mounted) return;
    setState(() {
      _isOffline = false;
      _hasLoadError = false;
      _lastLoadError = null;
      _failedUrl = null;
    });
    await _loadSite();
  }
}

class _NavIconButton extends StatelessWidget {
  const _NavIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.badgeCount = 0,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          constraints: const BoxConstraints.tightFor(width: 42, height: 42),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xFFF1F5F9),
            foregroundColor: AppConfig.primaryColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: Icon(icon, size: 22),
        ),
        if (badgeCount > 0)
          Positioned(
            top: -3,
            left: -3,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                constraints: const BoxConstraints(minWidth: 18),
                decoration: BoxDecoration(
                  color: AppConfig.unreadBadgeColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppConfig.fontFamily,
                    fontSize: 10.5,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SplashOverlay extends StatelessWidget {
  const _SplashOverlay({required this.strings, required this.progress});

  final AppStrings strings;
  final int progress;

  @override
  Widget build(BuildContext context) {
    final normalized = progress > 0 && progress <= 100 ? progress / 100 : null;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 220,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: normalized,
                    minHeight: 7,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppConfig.secondaryColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                strings.loading,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (progress > 0 && progress < 100) ...[
                const SizedBox(height: 4),
                Text(
                  '$progress%',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppConfig.secondaryDarkColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionPanel extends StatelessWidget {
  const _ConnectionPanel({
    required this.strings,
    required this.onRetry,
    this.errorDetail,
  });

  final AppStrings strings;
  final VoidCallback onRetry;
  final String? errorDetail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.wifi_off_rounded,
                  size: 38,
                  color: colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                strings.connectionTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                strings.connectionMessage,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (errorDetail != null && errorDetail!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  errorDetail!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(strings.tryAgain),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
