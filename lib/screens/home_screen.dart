import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app.dart';
import '../config/app_config.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _downloadChannel = MethodChannel(AppConfig.downloadsMethodChannel);

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final WebViewController _controller;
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
  bool _isDrawerOpen = false;
  bool _siteRequested = false;
  int _progress = 0;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = WebViewController();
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
    _loadAppVersion();
    // Defer background update & notification requests so WebView loads first.
    _startupChecksTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      if (AppConfig.enableUpdates) {
        unawaited(_runStartupUpdateCheck());
      }
      if (AppConfig.enableNotifications) {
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
        await _controller.setNavigationDelegate(
          NavigationDelegate(
            onProgress: (progress) {
              if (!mounted) return;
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
    if (state == AppLifecycleState.resumed &&
        mounted &&
        AppConfig.enableUpdates &&
        AppConfig.forceAllUpdates) {
      unawaited(_runStartupUpdateCheck(forceFresh: false));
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

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _appVersion = info.version);
    } catch (_) {
      // Ignore version lookup failures in drawer footer.
    }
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
    _notificationsTimer?.cancel();
    _splashTimeoutTimer?.cancel();
    _startupChecksTimer?.cancel();
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return PopScope(
      canPop: !_isDrawerOpen && !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isDrawerOpen) {
          _scaffoldKey.currentState?.closeDrawer();
          return;
        }
        if (_canGoBack) _goBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        onDrawerChanged: (isOpen) {
          if (mounted && _isDrawerOpen != isOpen) {
            setState(() => _isDrawerOpen = isOpen);
          }
        },
        // In Arabic (RTL), `drawer` opens from the right side.
        drawer: _buildDrawer(strings),
        appBar: AppBar(
          leadingWidth: 68,
          leading: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Center(
              child: Builder(
                builder: (scaffoldContext) => _NavIconButton(
                  tooltip: strings.menu,
                  icon: Icons.menu_rounded,
                  onPressed: () {
                    final scaffold =
                        _scaffoldKey.currentState ??
                        Scaffold.maybeOf(scaffoldContext);
                    if (scaffold == null) return;
                    if (scaffold.isDrawerOpen) {
                      scaffold.closeDrawer();
                    } else {
                      scaffold.openDrawer();
                    }
                  },
                ),
              ),
            ),
          ),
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
        body: Column(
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
      ),
    );
  }

  Widget _buildDrawer(AppStrings strings) {
    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  AppConfig.primaryColor,
                  AppConfig.headerGradientMidColor,
                  AppConfig.secondaryColor,
                ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: AppConfig.designerAvatarAsset.isNotEmpty
                              ? const CircleAvatar(
                                  radius: 34,
                                  backgroundImage: AssetImage(
                                    AppConfig.designerAvatarAsset,
                                  ),
                                )
                              : const CircleAvatar(
                                  radius: 34,
                                  backgroundColor: AppConfig.surfaceColor,
                                  child: Icon(
                                    Icons.person_rounded,
                                    size: 34,
                                    color: AppConfig.primaryColor,
                                  ),
                                ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'إغلاق القائمة',
                          onPressed: () =>
                              _scaffoldKey.currentState?.closeDrawer(),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: .16),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2E000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Image.asset(
                                  AppConfig.brandIconAsset,
                                  width: 28,
                                  height: 28,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              strings.appName,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    letterSpacing: 2.2,
                                    height: 1.1,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              children: [
                _DrawerMenuTile(
                  icon: Icons.chat_rounded,
                  iconColor: const Color(0xFF16A34A),
                  iconBackground: const Color(0xFFF0FDF4),
                  iconBorderColor: const Color(0xFFBBF7D0),
                  title: 'واتساب',
                  subtitle: 'تواصل معنا مباشرة',
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    color: Color(0xFF94A3B8),
                  ),
                  onTap: () {
                    _scaffoldKey.currentState?.closeDrawer();
                    unawaited(_openExternal(Uri.parse(AppConfig.whatsappUrl)));
                  },
                ),
                const SizedBox(height: 8),
                _DrawerMenuTile(
                  icon: Icons.settings_outlined,
                  title: strings.settings,
                  subtitle: 'التحديثات وحول التطبيق',
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    color: Color(0xFF94A3B8),
                  ),
                  onTap: () {
                    _scaffoldKey.currentState?.closeDrawer();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SettingsScreen(strings: strings),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (_appVersion.isNotEmpty) ...[
            const Divider(),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Center(
                  child: Text(
                    'الإصدار $_appVersion',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ),
          ],
        ],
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

class _DrawerMenuTile extends StatelessWidget {
  const _DrawerMenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.iconColor = AppConfig.secondaryDarkColor,
    this.iconBackground = const Color(0xFFF0FDFA),
    this.iconBorderColor = const Color(0xFFCCFBF1),
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color iconColor;
  final Color iconBackground;
  final Color iconBorderColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: iconBorderColor),
                ),
                child: Icon(
                  icon,
                  color: iconColor,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        ),
      ),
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
