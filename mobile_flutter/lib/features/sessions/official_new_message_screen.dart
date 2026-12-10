import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/sessions_api.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import 'session_list_screen.dart' show sessionsListProvider;

/// "New message" for the official Uniscope account: search a student or mentor
/// by name or ID, tap them, and the chat opens (the backend find-or-creates
/// it, see SessionsService.startChatWithStudent). Chat only — nothing here
/// can start a call. Reached from the official account's Sessions tab only.
class OfficialNewMessageScreen extends ConsumerStatefulWidget {
  const OfficialNewMessageScreen({super.key});

  @override
  ConsumerState<OfficialNewMessageScreen> createState() =>
      _OfficialNewMessageScreenState();
}

class _OfficialNewMessageScreenState
    extends ConsumerState<OfficialNewMessageScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<OfficialUser> _results = const [];
  bool _loading = false;
  String? _error;

  /// Id of the person whose chat is being opened (disables further taps).
  String? _opening;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    final q = text.trim();
    if (q.length < 2) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    try {
      final rows = await ref.read(sessionsApiProvider).searchUsersAsOfficial(q);
      // A newer keystroke has already replaced this query.
      if (!mounted || _controller.text.trim() != q) return;
      setState(() {
        _results = rows;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted || _controller.text.trim() != q) return;
      setState(() {
        _loading = false;
        _error = 'Could not search. Check your connection and try again.';
      });
    }
  }

  Future<void> _open(OfficialUser user) async {
    if (_opening != null) return;
    setState(() => _opening = user.id);
    final router = GoRouter.of(context);
    try {
      final session = await ref
          .read(sessionsApiProvider)
          .startChatWithStudent(user.id);
      ref.invalidate(sessionsListProvider);
      if (!mounted) return;
      // Back from the chat lands on the Sessions list, not on this search.
      router.pop();
      router.push('/chats/room', extra: {'sessionId': session.id});
    } catch (e) {
      if (!mounted) return;
      setState(() => _opening = null);
      showAppSnackBar(
        context,
        e is DioException && e.message != null
            ? e.message!
            : 'Could not open the chat. Try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('New message')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Search a student or mentor by name or ID',
                ),
              ),
            ),
            Expanded(child: _body(query)),
          ],
        ),
      ),
    );
  }

  Widget _body(String query) {
    if (_error != null) {
      return ListView(
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Search failed',
            message: _error!,
            actionLabel: 'Retry',
            onAction: () => _search(query),
          ),
        ],
      );
    }
    if (query.length < 2) {
      return ListView(
        children: const [
          SizedBox(height: 60),
          EmptyState(
            icon: Icons.forum_rounded,
            title: 'Message a student or mentor',
            message:
                'Type at least 2 letters of a name, or the start of an ID. The chat is messages only, no calls.',
          ),
        ],
      );
    }
    if (_loading && _results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_results.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 60),
          EmptyState(
            icon: Icons.person_search_rounded,
            title: 'No one found',
            message: 'Try another name, or the start of their ID.',
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      itemCount: _results.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, thickness: 1, color: AppColors.border),
      itemBuilder: (context, i) {
        final u = _results[i];
        final opening = _opening == u.id;
        return ListTile(
          enabled: _opening == null,
          onTap: () => _open(u),
          leading: AppAvatar(name: u.displayName, avatarUrl: u.avatarUrl),
          title: Text(
            u.displayName,
            style: const TextStyle(fontWeight: AppFont.bold),
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [
              u.isMentor ? 'Mentor' : 'Student',
              if (u.uniqueId != null) u.uniqueId!,
            ].join(' · '),
          ),
          trailing: opening
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.chat_bubble_rounded, color: AppColors.primary),
        );
      },
    );
  }
}
