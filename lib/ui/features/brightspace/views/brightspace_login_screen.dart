import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/brightspace_account.dart';
import '../view_models/brightspace_providers.dart';

class BrightspaceLoginScreen extends ConsumerStatefulWidget {
  const BrightspaceLoginScreen({required this.origin, super.key});

  final String origin;

  @override
  ConsumerState<BrightspaceLoginScreen> createState() =>
      _BrightspaceLoginScreenState();
}

class _BrightspaceLoginScreenState
    extends ConsumerState<BrightspaceLoginScreen> {
  WebViewController? _controller;
  String? _message;
  bool _preparing = true;
  bool _clearing = false;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final origin = brightspaceOrigin(widget.origin);
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        if (mounted) {
          setState(() {
            _preparing = false;
            _message = 'Brightspace sign-in is available in the Android app.';
          });
        }
        return;
      }
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              Uri.tryParse(request.url)?.scheme == 'https'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(
                () => _message = 'Could not open the login page. Check your connection and try again.',
              );
            }
          },
          onSslAuthError: (error) {
            error.cancel();
            if (mounted) {
              setState(
                () => _message = 'Could not establish a secure connection to the login page.',
              );
            }
          },
        ),
      );
      await controller.loadRequest(origin.resolve('/d2l/login'));
      if (mounted) {
        setState(() {
          _controller = controller;
          _preparing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preparing = false;
          _message = 'Could not open Brightspace sign-in. Go back and check the school address.';
        });
      }
    }
  }

  Future<void> _finishLogin() async {
    setState(() => _message = null);
    final connected = await ref
        .read(brightspaceActionsProvider.notifier)
        .finishLogin(widget.origin);
    if (!mounted) return;
    if (connected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pop(true);
      });
    } else {
      final error = ref.read(brightspaceActionsProvider).error;
      setState(
        () => _message =
            error is BrightspaceException &&
                error.kind == BrightspaceFailure.expired
            ? 'Finish signing in to Brightspace, then tap Continue.'
            : error.toString(),
      );
    }
  }

  Future<void> _useAnotherAccount() async {
    setState(() {
      _clearing = true;
      _message = null;
    });
    try {
      await ref.read(brightspaceBrowserSessionProvider).clear();
      await _controller!.clearCache();
      await _controller!.loadRequest(
        brightspaceOrigin(widget.origin).resolve('/d2l/login'),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Could not reset the sign-in page. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _clearing || ref.watch(brightspaceActionsProvider).isLoading;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Sign in to Brightspace')),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  'Sign in on your school’s page, then tap Continue.',
                ),
              ),
              if (_progress < 100 && _controller != null)
                LinearProgressIndicator(value: _progress / 100),
              Expanded(
                child: _controller != null
                    ? AbsorbPointer(
                        absorbing: busy,
                        child: WebViewWidget(controller: _controller!),
                      )
                    : Center(
                        child: _preparing
                            ? const CircularProgressIndicator()
                            : const Icon(Icons.school_outlined, size: 48),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_message != null) ...[
                      Text(
                        _message!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: busy || _controller == null
                              ? null
                              : _useAnotherAccount,
                          child: const Text('Use another account'),
                        ),
                        FilledButton(
                          onPressed: busy || _controller == null
                              ? null
                              : _finishLogin,
                          child: Text(busy ? 'Connecting…' : 'Continue'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
