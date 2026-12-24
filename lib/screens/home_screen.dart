import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isArabic,
  });

  final AppStrings strings;
  final bool isDark;
  final bool isArabic;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _siteUri = 'https://ibrix-ibra7im.github.io/';
  static const _downloadChannel = MethodChannel('ibrix/downloads');

  late final WebViewController _controller;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _isLoading = true;
  bool _isOffline = false;
  bool _hasLoadError = false;
  bool _canGoBack = false;
  bool _siteRequested = false;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    if (!kIsWeb) {
      _controller
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(
          widget.isDark ? const Color(0xFF111827) : const Color(0xFFF7F9FC),
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (progress) {
              if (mounted) setState(() => _progress = progress);
            },
            onPageStarted: (_) {
              if (mounted) {
                setState(() {
                  _isLoading = true;
                  _hasLoadError = false;
                });
              }
            },
            onPageFinished: (_) => _pageLoaded(),
            onWebResourceError: (error) {
              if (error.isForMainFrame == true) _pageFailed();
            },
            onHttpError: (error) {
              final statusCode = error.response?.statusCode;
              if (statusCode != null && statusCode >= 500) _pageFailed();
            },
            onNavigationRequest: _handleNavigation,
          ),
        );
    }
    _watchConnectivity();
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
      setState(() {
        _isOffline = true;
        _isLoading = false;
      });
      return;
    }
    final wasOffline = _isOffline;
    setState(() => _isOffline = false);
    if (wasOffline || !_siteRequested) _loadSite();
  }

  NavigationDecision _handleNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;

    if (_isDownloadLink(uri)) {
      unawaited(_downloadFile(uri));
      return NavigationDecision.prevent;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      if (uri.host == Uri.parse(_siteUri).host) {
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
    }
    return NavigationDecision.prevent;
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
                  ? (widget.isArabic
                        ? 'يلزم السماح بالوصول إلى التخزين لتنزيل الملف.'
                        : 'Storage access is required to download this file.')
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
    });
    _updateBackAvailability();
  }

  void _pageFailed() {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _hasLoadError = true;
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
    });
    await _controller.loadRequest(Uri.parse(_siteUri));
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
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canGoBack) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 58,
          actions: [
            IconButton(
              tooltip: strings.refresh,
              onPressed: _loadSite,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const SizedBox(width: 4),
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
                  if (!kIsWeb && _isLoading && !_isOffline)
                    _SplashOverlay(strings: strings),
                  if (_isOffline || _hasLoadError)
                    _ConnectionPanel(strings: strings, onRetry: _retry),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _retry() async {
    final results = await Connectivity().checkConnectivity();
    final connected = results.any(
      (result) => result != ConnectivityResult.none,
    );
    if (!mounted) return;
    if (connected) {
      setState(() => _isOffline = false);
      _loadSite();
    } else {
      setState(() => _isOffline = true);
    }
  }
}

class _SplashOverlay extends StatelessWidget {
  const _SplashOverlay({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 132,
              child: LinearProgressIndicator(
                minHeight: 3,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              strings.loading,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionPanel extends StatelessWidget {
  const _ConnectionPanel({required this.strings, required this.onRetry});

  final AppStrings strings;
  final VoidCallback onRetry;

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
