import 'package:flutter/material.dart';

import 'state_views.dart';

/// Loads data once, shows [LoadingView] / [ErrorView] (with Try again), then
/// hands the data to [builder]. [builder] gets a `reload` callback for
/// pull-to-refresh and after mutations.
///
/// Requests time out after 15 s in ApiClient, so loading never spins forever.
class AsyncLoader<T> extends StatefulWidget {
  const AsyncLoader({super.key, required this.load, required this.builder, this.refreshOn});

  final Future<T> Function() load;

  /// When this notifies (e.g. an appointment was booked elsewhere), reload.
  final Listenable? refreshOn;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  @override
  State<AsyncLoader<T>> createState() => _AsyncLoaderState<T>();
}

class _AsyncLoaderState<T> extends State<AsyncLoader<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.refreshOn?.addListener(_reload);
    _fetch();
  }

  @override
  void didUpdateWidget(AsyncLoader<T> old) {
    super.didUpdateWidget(old);
    if (old.refreshOn != widget.refreshOn) {
      old.refreshOn?.removeListener(_reload);
      widget.refreshOn?.addListener(_reload);
    }
  }

  @override
  void dispose() {
    widget.refreshOn?.removeListener(_reload);
    super.dispose();
  }

  /// Initial load and "Try again": full-screen spinner.
  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _reload();
  }

  /// Pull-to-refresh / after an edit: keeps the current data on screen.
  Future<void> _reload() async {
    final gen = ++_generation;
    try {
      final data = await widget.load();
      if (!mounted || gen != _generation) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
        _data = null; // show the error, not stale data
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView();
    if (_error != null) return ErrorView(error: _error!, onRetry: _fetch);
    return widget.builder(context, _data as T, _reload);
  }
}

/// Pull-to-refresh wrapper that always allows the pull gesture, even when the
/// content is short.
class RefreshableList extends StatelessWidget {
  const RefreshableList({super.key, required this.onRefresh, required this.children, this.padding});

  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding ?? const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: children,
        ),
      );
}

/// Centres content and caps its width on tablets (BLUEPRINT.md 5.7).
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.maxWidth = 600});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}
