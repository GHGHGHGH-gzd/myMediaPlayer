import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/constants.dart';
import '../../core/debouncer.dart';
import '../../core/theme.dart';
import '../../data/models/api_models.dart';
import '../../data/models/playlist.dart';
import '../../data/models/track.dart';
import '../../data/remote/error_mapper.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/search_input.dart';
import '../widgets/section_header.dart';
import '../widgets/track_tile.dart';
import 'playlist_detail_page.dart';

/// 搜索页（FR-16 / FR-17）：300ms 防抖、本地与在线并行检索、过期结果丢弃、历史与热词。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const List<String> _hotKeywords = [
    '轻音乐',
    '钢琴',
    'City Pop',
    'Lo-Fi',
    '爵士',
    '民谣',
    '夜晚',
    '专注',
  ];

  final Debouncer _debouncer = Debouncer(AppConstants.searchDebounce);
  final TextEditingController _controller = TextEditingController();

  int _searchSeq = 0;
  bool _loading = false;
  bool _localDone = false;
  bool _onlineDone = false;
  String _keyword = '';
  List<Track> _localResults = const [];
  List<Track> _onlineTracks = const [];
  List<Playlist> _onlinePlaylists = const [];
  String? _onlineError;

  @override
  void dispose() {
    _debouncer.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _debouncer.cancel();
      _searchSeq++;
      setState(() {
        _keyword = '';
        _loading = false;
        _localDone = false;
        _onlineDone = false;
        _localResults = const [];
        _onlineTracks = const [];
        _onlinePlaylists = const [];
        _onlineError = null;
      });
      return;
    }
    _debouncer.run(() => _runSearch(trimmed));
  }

  void _onSubmitted(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    _debouncer.cancel();
    unawaited(_runSearch(trimmed));
  }

  void _searchNow(String keyword) {
    _debouncer.cancel();
    _controller.text = keyword;
    _controller.selection = TextSelection.collapsed(offset: keyword.length);
    unawaited(_runSearch(keyword));
  }

  void _clearInput() {
    _controller.clear();
    _onChanged('');
  }

  Future<void> _runSearch(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty || !mounted) return;
    final seq = ++_searchSeq;
    final deps = context.read<AppDependencies>();
    final userPlaylist = context.read<UserPlaylistNotifier>();
    setState(() {
      _keyword = trimmed;
      _loading = true;
      _localDone = false;
      _onlineDone = false;
      _localResults = const [];
      _onlineTracks = const [];
      _onlinePlaylists = const [];
      _onlineError = null;
    });
    unawaited(userPlaylist.addSearchHistory(trimmed).catchError((Object _) {}));
    unawaited(_searchLocal(deps, trimmed, seq));
    unawaited(_searchOnline(deps, trimmed, seq));
  }

  Future<void> _searchLocal(AppDependencies deps, String keyword, int seq) async {
    List<Track> results;
    try {
      results = await deps.trackDao.searchLocalTracks(keyword);
    } catch (_) {
      results = const [];
    }
    // 过期结果直接丢弃，避免慢请求覆盖新关键词的结果（FR-17）。
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _localResults = results;
      _localDone = true;
      _loading = !(_localDone && _onlineDone);
    });
  }

  Future<void> _searchOnline(AppDependencies deps, String keyword, int seq) async {
    OnlineSearchResult? result;
    String? error;
    try {
      result = await deps.musicRepository.searchOnline(keyword);
    } catch (e) {
      error = ErrorMapper.messageOf(e);
    }
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _onlineDone = true;
      if (result != null) {
        _onlineTracks = result.tracks;
        _onlinePlaylists = result.playlists;
        _onlineError = null;
      } else {
        _onlineError = error ?? '在线搜索失败，请稍后重试';
      }
      _loading = !(_localDone && _onlineDone);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('搜索', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                SearchInput(
                  controller: _controller,
                  onChanged: _onChanged,
                  onSubmitted: _onSubmitted,
                  onClear: _clearInput,
                ),
              ],
            ),
          ),
          Expanded(child: _keyword.isEmpty ? _buildIdle() : _buildResults()),
        ],
      ),
    );
  }

  Widget _buildIdle() {
    return Selector<UserPlaylistNotifier, List<String>>(
      selector: (_, u) => u.searchHistory,
      builder: (context, history, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (history.isNotEmpty) ...[
              Row(
                children: [
                  const Text('搜索历史', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => context.read<UserPlaylistNotifier>().clearSearchHistory(),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('清空', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final keyword in history)
                    _KeywordChip(label: keyword, onTap: () => _searchNow(keyword)),
                ],
              ),
              const SizedBox(height: 20),
            ],
            const Text('热门搜索', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final keyword in _hotKeywords)
                  _KeywordChip(
                    label: keyword,
                    highlight: true,
                    onTap: () => _searchNow(keyword),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildResults() {
    final hasAny = _localResults.isNotEmpty ||
        _onlineTracks.isNotEmpty ||
        _onlinePlaylists.isNotEmpty;
    if (_loading && !hasAny) return const LoadingView(label: '正在搜索…');
    if (!hasAny) {
      if (_onlineError != null && !_loading) {
        return ErrorRetryView(
          message: '在线搜索失败：$_onlineError',
          onRetry: () => _runSearch(_keyword),
        );
      }
      if (_loading) return const LoadingView(label: '正在搜索…');
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: '未找到「$_keyword」相关结果',
        message: '换个关键词试试，或检查网络连接',
      );
    }
    final coordinator = context.read<PlaybackCoordinator>();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (_loading) const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
        if (_localResults.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: '本地曲目 · ${_localResults.length}',
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            ),
          ),
          SliverFixedExtentList(
            itemExtent: TrackTile.height,
            delegate: SliverChildBuilderDelegate(
              (context, index) => TrackTile(
                track: _localResults[index],
                onTap: () => coordinator.playTracks(_localResults, startIndex: index),
              ),
              childCount: _localResults.length,
              addAutomaticKeepAlives: false,
            ),
          ),
        ],
        if (_onlineTracks.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: '在线曲目 · ${_onlineTracks.length}',
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            ),
          ),
          SliverFixedExtentList(
            itemExtent: TrackTile.height,
            delegate: SliverChildBuilderDelegate(
              (context, index) => TrackTile(
                track: _onlineTracks[index],
                onTap: () => coordinator.playTracks(_onlineTracks, startIndex: index),
              ),
              childCount: _onlineTracks.length,
              addAutomaticKeepAlives: false,
            ),
          ),
        ],
        if (_onlinePlaylists.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: '在线歌单 · ${_onlinePlaylists.length}',
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            ),
          ),
          SliverList.builder(
            itemCount: _onlinePlaylists.length,
            itemBuilder: (context, index) {
              final playlist = _onlinePlaylists[index];
              return ListTile(
                leading: CoverArt(
                  imageUrl: playlist.coverUrl,
                  size: 48,
                  radius: 10,
                  seedText: playlist.id,
                ),
                title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${playlist.trackCount} 首',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PlaylistDetailPage(playlist: playlist),
                  ),
                ),
              );
            },
          ),
        ],
        if (_onlineError != null)
          SliverToBoxAdapter(
            child: ErrorRetryView(
              compact: true,
              message: '在线搜索失败：$_onlineError',
              onRetry: () => _runSearch(_keyword),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

class _KeywordChip extends StatelessWidget {
  const _KeywordChip({
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: highlight ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
