import 'package:flutter/material.dart';
import '../../../../../services/web_search_service.dart';
import '../../../../../services/server_service.dart';
import '../../../../widgets/message_view.dart';
import '../../../../widgets/search_input_decoration.dart';
import 'web_song_detail_screen.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../../widgets/app_icon.dart';

class WebSearchScreen extends StatefulWidget {
  final ServerService? serverService;

  const WebSearchScreen({super.key, this.serverService});

  @override
  State<WebSearchScreen> createState() => _WebSearchScreenState();
}

class _WebSearchScreenState extends State<WebSearchScreen> {
  final _searchController = TextEditingController();
  final _searchService = WebSearchService();

  List<WebSongResult> _results = [];
  bool _isLoading = false;
  bool _hasSearched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _error = null;
      _results = [];
    });

    try {
      final results = await _searchService.searchTitles(query);
      if (mounted) {
        setState(() {
          _results = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Search failed. Please check your connection and try again.';
          _isLoading = false;
        });
      }
    }
  }

  void _openResult(WebSongResult result) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WebSongDetailScreen(
          title: result.title,
          sourceUrl: result.resolvedSource,
          serverService: widget.serverService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Web Search (beta)'), elevation: 0),
      body: Column(
        children: [
          _buildSearchBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final hasText = _searchController.text.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: searchInputDecoration(
                hintText: 'Search Tamil Christian songs…',
                hasValue: hasText,
                onClear: () => _searchController.clear(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _isLoading ? null : _search,
            icon: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : AppIcon(HugeIcons.strokeRoundedGlobalSearch),
            tooltip: 'Search',
            style: IconButton.styleFrom(minimumSize: const Size.square(48)),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Searching…'),
          ],
        ),
      );
    }

    if (_error != null) {
      return MessageView(
        icon: HugeIcons.strokeRoundedWifiDisconnected01,
        title: _error!,
        action: OutlinedButton(onPressed: _search, child: const Text('Retry')),
      );
    }

    if (!_hasSearched) {
      return const MessageView(
        icon: HugeIcons.strokeRoundedGlobe02,
        title: 'Search for Tamil Christian songs from the web',
      );
    }

    if (_results.isEmpty) {
      return const MessageView(
        icon: HugeIcons.strokeRoundedSearchRemove,
        title: 'No results found',
        subtitle: 'Try a different search term.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final result = _results[index];
        return _buildResultTile(result);
      },
    );
  }

  Widget _buildResultTile(WebSongResult result) {
    final domain = _extractDomain(result.resolvedSource);

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _openResult(result),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        AppIcon(
                          HugeIcons.strokeRoundedGlobe02,
                          size: 13,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            domain,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppIcon(HugeIcons.strokeRoundedArrowRight01),
            ],
          ),
        ),
      ),
    );
  }

  String _extractDomain(String url) {
    try {
      return Uri.parse(url).host.replaceFirst('www.', '');
    } catch (_) {
      return url;
    }
  }
}
