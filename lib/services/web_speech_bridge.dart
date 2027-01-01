import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../config/app_config.dart';

/// Bridges the Web Speech API (`window.speechSynthesis`) inside Android WebView
/// to Android's native `TextToSpeech` engine via `MethodChannel`.
class WebSpeechBridge {
  WebSpeechBridge(this._controller);

  static const String jsChannelName = 'IbrixTtsBridge';
  static const MethodChannel _channel =
      MethodChannel(AppConfig.ttsMethodChannel);

  final WebViewController _controller;
  bool _attached = false;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> attach() async {
    if (!isSupported || _attached) return;
    _attached = true;

    _channel.setMethodCallHandler(_handleNativeEvent);
    await _controller.addJavaScriptChannel(
      jsChannelName,
      onMessageReceived: (message) {
        _handleJsMessage(message.message);
      },
    );
  }

  Future<void> injectPolyfill() async {
    if (!isSupported) return;
    try {
      final rawVoices =
          await _channel.invokeListMethod<dynamic>('getVoices') ?? const [];
      final voices = rawVoices
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
      final encodedVoices = jsonEncode(voices);
      await _controller.runJavaScript(_buildPolyfillScript(encodedVoices));
    } catch (_) {
      // Ignore transient JS injection failures during page transitions.
    }
  }

  Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {
      // Ignore stop failures on teardown.
    }
  }

  void dispose() {
    if (!_attached) return;
    _channel.setMethodCallHandler(null);
    _attached = false;
  }

  Future<void> _handleNativeEvent(MethodCall call) async {
    if (call.method != 'onTtsEvent') return;
    final args = call.arguments;
    if (args is! Map) return;
    final id = args['id']?.toString();
    final event = args['event']?.toString();
    if (id == null || event == null) return;

    final safeId = jsonEncode(id);
    final safeEvent = jsonEncode(event);
    try {
      await _controller.runJavaScript(
        'if (window.__ibrixTtsDispatch) { window.__ibrixTtsDispatch($safeId, $safeEvent); }',
      );
    } catch (_) {
      // Ignore if page navigated away before callback arrived.
    }
  }

  Future<void> _handleJsMessage(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final action = decoded['action']?.toString();
      if (action == 'stop') {
        await _channel.invokeMethod<void>('stop');
        return;
      }
      if (action == 'speak') {
        await _channel.invokeMethod<bool>('speak', {
          'id': decoded['id']?.toString() ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          'text': decoded['text']?.toString() ?? '',
          'lang': decoded['lang']?.toString() ?? '',
          'rate': (decoded['rate'] as num?)?.toDouble() ?? 1.0,
          'pitch': (decoded['pitch'] as num?)?.toDouble() ?? 1.0,
          'volume': (decoded['volume'] as num?)?.toDouble() ?? 1.0,
        });
      }
    } catch (_) {
      // Ignore malformed messages from page scripts.
    }
  }

  static String _buildPolyfillScript(String encodedVoices) => '''
(function() {
  var nativeVoices = $encodedVoices;
  if (!Array.isArray(nativeVoices) || nativeVoices.length === 0) {
    nativeVoices = [
      { name: 'IBRIX English', lang: 'en-US', default: true },
      { name: 'IBRIX Arabic', lang: 'ar-SA', default: false }
    ];
  }

  if (window.__ibrixSpeechPolyfilled) {
    if (window.__ibrixUpdateVoices) {
      window.__ibrixUpdateVoices(nativeVoices);
    }
    return;
  }
  window.__ibrixSpeechPolyfilled = true;

  var utterances = {};
  var nextId = 1;
  var synthListeners = { voiceschanged: [] };

  function normalizeVoices(list) {
    return list.map(function(v, i) {
      return {
        voiceURI: v.name || ('ibrix-voice-' + i),
        name: v.name || ('IBRIX Voice ' + i),
        lang: v.lang || 'en-US',
        localService: true,
        'default': Boolean(v['default'])
      };
    });
  }

  var voices = normalizeVoices(nativeVoices);

  function IbrixSpeechSynthesisUtterance(text) {
    this.text = text == null ? '' : String(text);
    this.lang = '';
    this.voice = null;
    this.volume = 1;
    this.rate = 1;
    this.pitch = 1;
    this.onstart = null;
    this.onend = null;
    this.onerror = null;
    this.onpause = null;
    this.onresume = null;
    this.onmark = null;
    this.onboundary = null;
    this.__listeners = {};
  }

  IbrixSpeechSynthesisUtterance.prototype.addEventListener = function(type, cb) {
    if (!this.__listeners[type]) this.__listeners[type] = [];
    this.__listeners[type].push(cb);
  };

  IbrixSpeechSynthesisUtterance.prototype.removeEventListener = function(type, cb) {
    if (!this.__listeners[type]) return;
    this.__listeners[type] = this.__listeners[type].filter(function(fn) { return fn !== cb; });
  };

  IbrixSpeechSynthesisUtterance.prototype.dispatch = function(type) {
    var evt = { type: type, utterance: this, target: this, currentTarget: this };
    var handler = this['on' + type];
    if (typeof handler === 'function') {
      try { handler.call(this, evt); } catch (_) {}
    }
    var list = this.__listeners[type] || [];
    for (var i = 0; i < list.length; i++) {
      try { list[i].call(this, evt); } catch (_) {}
    }
  };

  var synth = {
    speaking: false,
    pending: false,
    paused: false,
    onvoiceschanged: null,
    getVoices: function() {
      return voices.slice();
    },
    addEventListener: function(type, cb) {
      if (!synthListeners[type]) synthListeners[type] = [];
      synthListeners[type].push(cb);
    },
    removeEventListener: function(type, cb) {
      if (!synthListeners[type]) return;
      synthListeners[type] = synthListeners[type].filter(function(fn) { return fn !== cb; });
    },
    dispatchEvent: function(evt) {
      if (!evt || !evt.type) return true;
      var handler = this['on' + evt.type];
      if (typeof handler === 'function') {
        try { handler.call(this, evt); } catch (_) {}
      }
      var list = synthListeners[evt.type] || [];
      for (var i = 0; i < list.length; i++) {
        try { list[i].call(this, evt); } catch (_) {}
      }
      return true;
    },
    speak: function(utterance) {
      if (!utterance) return;
      var id = 'utt_' + (nextId++);
      utterances[id] = utterance;
      synth.speaking = true;
      synth.pending = false;
      synth.paused = false;

      var lang = utterance.lang || (utterance.voice && utterance.voice.lang) || '';
      var rate = Number(utterance.rate);
      if (!isFinite(rate) || rate <= 0) rate = 1;
      var pitch = Number(utterance.pitch);
      if (!isFinite(pitch) || pitch <= 0) pitch = 1;
      var volume = Number(utterance.volume);
      if (!isFinite(volume)) volume = 1;

      try {
        window.$jsChannelName.postMessage(JSON.stringify({
          action: 'speak',
          id: id,
          text: utterance.text == null ? '' : String(utterance.text),
          lang: lang,
          rate: rate,
          pitch: pitch,
          volume: volume
        }));
      } catch (_) {
        synth.speaking = false;
        delete utterances[id];
        if (typeof utterance.dispatch === 'function') {
          utterance.dispatch('error');
        }
      }
    },
    cancel: function() {
      synth.speaking = false;
      synth.pending = false;
      synth.paused = false;
      utterances = {};
      try {
        window.$jsChannelName.postMessage(JSON.stringify({ action: 'stop' }));
      } catch (_) {}
    },
    pause: function() {
      synth.paused = true;
    },
    resume: function() {
      synth.paused = false;
    }
  };

  window.__ibrixTtsDispatch = function(id, event) {
    var utterance = utterances[id];
    if (event === 'start') {
      synth.speaking = true;
    } else if (event === 'end' || event === 'error') {
      synth.speaking = false;
      delete utterances[id];
    }
    if (utterance && typeof utterance.dispatch === 'function') {
      utterance.dispatch(event);
    }
  };

  window.__ibrixUpdateVoices = function(list) {
    if (Array.isArray(list) && list.length > 0) {
      voices = normalizeVoices(list);
      synth.dispatchEvent({ type: 'voiceschanged' });
    }
  };

  try {
    Object.defineProperty(window, 'SpeechSynthesisUtterance', {
      value: IbrixSpeechSynthesisUtterance,
      writable: true,
      configurable: true
    });
  } catch (_) {
    window.SpeechSynthesisUtterance = IbrixSpeechSynthesisUtterance;
  }

  try {
    Object.defineProperty(window, 'speechSynthesis', {
      value: synth,
      writable: true,
      configurable: true
    });
  } catch (_) {
    window.speechSynthesis = synth;
  }

  synth.dispatchEvent({ type: 'voiceschanged' });
})();
''';
}
