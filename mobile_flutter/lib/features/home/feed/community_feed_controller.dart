import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../state/auth_controller.dart';
import 'scope_post.dart';

enum FeedFilter { all, insight, ask, tip, story, saved, mine }

extension FeedFilterX on FeedFilter {
  String get label => switch (this) {
        FeedFilter.all => 'All',
        FeedFilter.insight => 'Insight',
        FeedFilter.ask => 'Ask',
        FeedFilter.tip => 'Tip',
        FeedFilter.story => 'Story',
        FeedFilter.saved => 'Saved',
        FeedFilter.mine => 'My posts',
      };

  PostType? get type => switch (this) {
        FeedFilter.insight => PostType.insight,
        FeedFilter.ask => PostType.ask,
        FeedFilter.tip => PostType.tip,
        FeedFilter.story => PostType.story,
        _ => null,
      };

  /// Whether a freshly written post belongs in this view.
  bool shows(ScopePost p) =>
      this == FeedFilter.all || this == FeedFilter.mine || type == p.type;
}

class CommunityFeedState {
  const CommunityFeedState({
    this.filter = FeedFilter.all,
    this.posts = const [],
    this.next,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final FeedFilter filter;
  final List<ScopePost> posts;
  final String? next;
  final bool loading;
  final bool loadingMore;
  final String? error;

  CommunityFeedState copyWith({
    List<ScopePost>? posts,
    String? next,
    bool clearNext = false,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) =>
      CommunityFeedState(
        filter: filter,
        posts: posts ?? this.posts,
        next: clearNext ? null : (next ?? this.next),
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        error: clearError ? null : (error ?? this.error),
      );
}

/// The Home feed's posts, one page at a time, with optimistic reactions and
/// saves (the change shows at once and is undone if the server says no).
class CommunityFeedController extends Notifier<CommunityFeedState> {
  int _generation = 0;

  CommunityApi get _api => ref.read(communityApiProvider);

  @override
  CommunityFeedState build() {
    // A different signed-in account starts from a clean feed.
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    Future.microtask(refresh);
    return const CommunityFeedState(loading: true);
  }

  Future<({List<ScopePost> posts, String? next})> _fetch(FeedFilter f, String? cursor) =>
      _api.list(
        type: f.type,
        saved: f == FeedFilter.saved,
        mine: f == FeedFilter.mine,
        cursor: cursor,
      );

  Future<void> refresh() async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await _fetch(state.filter, null);
      if (gen != _generation) return;
      state = state.copyWith(
        posts: page.posts,
        next: page.next,
        clearNext: page.next == null,
        loading: false,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loading: false, error: e.toString());
    }
  }

  Future<void> setFilter(FeedFilter f) {
    if (f == state.filter && state.error == null) return Future.value();
    _generation++;
    state = CommunityFeedState(filter: f, loading: true);
    return refresh();
  }

  Future<void> loadMore() async {
    final cursor = state.next;
    if (cursor == null || state.loadingMore || state.loading) return;
    final gen = _generation;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await _fetch(state.filter, cursor);
      if (gen != _generation) return;
      state = state.copyWith(
        posts: [...state.posts, ...page.posts],
        next: page.next,
        clearNext: page.next == null,
        loadingMore: false,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loadingMore: false, error: e.toString());
    }
  }

  void _replace(ScopePost p) {
    state = state.copyWith(
      posts: [for (final x in state.posts) x.id == p.id ? p : x],
    );
  }

  /// Tapping the reaction you already gave takes it back. Returns an error
  /// message when the server refused, null on success.
  Future<String?> react(ScopePost p, Reaction r) async {
    final next = p.myReaction == r ? null : r;
    final counts = Map<Reaction, int>.from(p.counts);
    if (p.myReaction != null) {
      counts[p.myReaction!] = (counts[p.myReaction!] ?? 1) - 1;
    }
    if (next != null) counts[next] = (counts[next] ?? 0) + 1;
    _replace(p.copyWith(counts: counts, myReaction: next, clearReaction: next == null));
    try {
      final res = await _api.react(p.id, next);
      final current = state.posts.where((x) => x.id == p.id).firstOrNull;
      if (current != null) {
        _replace(current.copyWith(
          counts: res.counts,
          myReaction: res.mine,
          clearReaction: res.mine == null,
        ));
      }
      return null;
    } catch (e) {
      _replace(p);
      return e.toString();
    }
  }

  Future<String?> toggleSave(ScopePost p) async {
    final saved = !p.saved;
    if (!saved && state.filter == FeedFilter.saved) {
      state = state.copyWith(posts: state.posts.where((x) => x.id != p.id).toList());
    } else {
      _replace(p.copyWith(saved: saved));
    }
    try {
      await _api.setSaved(p.id, saved);
      return null;
    } catch (e) {
      if (!saved && state.filter == FeedFilter.saved) {
        await refresh();
      } else {
        _replace(p);
      }
      return e.toString();
    }
  }

  /// A post the viewer just wrote or edited.
  void upsert(ScopePost p) {
    if (state.posts.any((x) => x.id == p.id)) {
      _replace(p);
    } else if (state.filter.shows(p)) {
      state = state.copyWith(posts: [p, ...state.posts]);
    }
  }

  void remove(String id) {
    state = state.copyWith(posts: state.posts.where((x) => x.id != id).toList());
  }

  void setCommentCount(String id, int count) {
    final p = state.posts.where((x) => x.id == id).firstOrNull;
    if (p != null) _replace(p.copyWith(commentCount: count));
  }
}

final communityFeedProvider =
    NotifierProvider.autoDispose<CommunityFeedController, CommunityFeedState>(
  CommunityFeedController.new,
);
