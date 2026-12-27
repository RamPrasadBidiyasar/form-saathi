import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/transfer_server.dart';

enum TransferError { offline, failed }

class TransferState {
  const TransferState({
    this.running = false,
    this.starting = false,
    this.urls = const [],
    this.urlIndex = 0,
    this.received = const [],
    this.shared = const [],
    this.error,
  });

  final bool running, starting;
  final List<String> urls;
  final int urlIndex;
  final List<File> received, shared;
  final TransferError? error;

  String? get url => urls.isEmpty ? null : urls[urlIndex.clamp(0, urls.length - 1)];

  TransferState copyWith({
    bool? running,
    bool? starting,
    List<String>? urls,
    int? urlIndex,
    List<File>? received,
    List<File>? shared,
    TransferError? error,
    bool clearError = false,
  }) => TransferState(
    running: running ?? this.running,
    starting: starting ?? this.starting,
    urls: urls ?? this.urls,
    urlIndex: urlIndex ?? this.urlIndex,
    received: received ?? this.received,
    shared: shared ?? this.shared,
    error: clearError ? null : (error ?? this.error),
  );
}

/// The phone and computer session. It lives with the app, not the screen, so
/// the connection stays open while the person switches tabs or uses a tool.
class TransferSession extends Notifier<TransferState> {
  late final TransferServer _server = TransferServer(onFile: (f) => state = state.copyWith(received: [f, ...state.received]));

  @override
  TransferState build() {
    ref.onDispose(_server.stop);
    return const TransferState();
  }

  Future<void> start() async {
    if (state.running || state.starting) return;
    state = state.copyWith(starting: true, clearError: true);
    try {
      final urls = await _server.start();
      if (urls.isEmpty) {
        await _server.stop();
        state = state.copyWith(starting: false, running: false, error: TransferError.offline);
      } else {
        state = state.copyWith(starting: false, running: true, urls: urls, urlIndex: 0);
      }
    } catch (_) {
      state = state.copyWith(starting: false, running: false, error: TransferError.failed);
    }
  }

  Future<void> stop() async {
    await _server.stop();
    state = state.copyWith(running: false, urls: const []);
  }

  void pickUrl(int i) => state = state.copyWith(urlIndex: i);

  void share(Iterable<File> files) {
    _server.shared.addAll(files);
    state = state.copyWith(shared: List.of(_server.shared));
  }

  void unshare(File f) {
    _server.shared.remove(f);
    state = state.copyWith(shared: List.of(_server.shared));
  }
}

final transferProvider = NotifierProvider<TransferSession, TransferState>(TransferSession.new);
