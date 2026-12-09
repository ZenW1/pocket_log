// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../console/pocket_log_console.dart';
import '../widgets/pocket_log_scope.dart';
import '../widgets/format.dart';

/// The captured console, newest line first, with search that steps through
/// every match.
class PocketLogConsolePage extends StatefulWidget {
  /// Creates the Console page.
  const PocketLogConsolePage({super.key});

  @override
  State<PocketLogConsolePage> createState() => _PocketLogConsolePageState();
}

class _PocketLogConsolePageState extends State<PocketLogConsolePage> {
  final _search = TextEditingController();
  final _scroll = ItemScrollController();
  final _positions = ItemPositionsListener.create();

  bool _searching = false;
  String _query = '';
  List<int> _matches = const [];
  int _current = -1;
  bool _showScrollToTop = false;

  PocketLogConsole? _watched;

  @override
  void initState() {
    super.initState();
    _positions.itemPositions.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final console = _console;
    if (console == _watched) return;
    _unwatch();
    _watched = console
      ..entries.addListener(_refreshMatches)
      ..minLevel.addListener(_refreshMatches);
  }

  void _unwatch() {
    _watched
      ?..entries.removeListener(_refreshMatches)
      ..minLevel.removeListener(_refreshMatches);
    _watched = null;
  }

  @override
  void dispose() {
    _unwatch();
    _positions.itemPositions.removeListener(_onScroll);
    _search.dispose();
    super.dispose();
  }

  PocketLogConsole get _console => PocketLogScope.toolOf(context).console;

  void _onScroll() {
    final positions = _positions.itemPositions.value;
    if (positions.isEmpty) return;
    final atTop = positions.any(
      (p) => p.index == 0 && p.itemLeadingEdge >= -0.1,
    );
    if (_showScrollToTop == atTop) setState(() => _showScrollToTop = !atTop);
  }

  List<int> _matchesOf(String query) {
    final entries = _console.visibleEntries;
    return <int>[
      if (query.isNotEmpty)
        for (var i = 0; i < entries.length; i++)
          if (entries[i].message.toLowerCase().contains(query)) i,
    ];
  }

  /// Keeps the matches in step with new lines and the level filter, without
  /// moving the list.
  void _refreshMatches() {
    if (_query.isEmpty || !mounted) return;
    final matches = _matchesOf(_query);
    setState(() {
      _matches = matches;
      _current = matches.isEmpty ? -1 : _current.clamp(0, matches.length - 1);
    });
  }

  void _runSearch() {
    final query = _search.text.trim().toLowerCase();
    final matches = _matchesOf(query);
    setState(() {
      _query = query;
      _matches = matches;
      _current = matches.isEmpty ? -1 : 0;
    });
    if (matches.isNotEmpty) _jumpTo(matches.first);
  }

  void _step(int by) {
    if (_matches.isEmpty) return;
    setState(() => _current = (_current + by) % _matches.length);
    _jumpTo(_matches[_current]);
  }

  void _jumpTo(int index) {
    if (_scroll.isAttached) _scroll.jumpTo(index: index);
  }

  void _closeSearch() {
    setState(() {
      _searching = false;
      _search.clear();
      _query = '';
      _matches = const [];
      _current = -1;
    });
  }

  List<TextSpan> _highlight(String text, Color base, bool isCurrent) {
    if (_query.isEmpty) {
      return [TextSpan(text: text, style: TextStyle(color: base))];
    }
    final lower = text.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (start < text.length) {
      final index = lower.indexOf(_query, start);
      if (index == -1) {
        spans.add(TextSpan(
            text: text.substring(start), style: TextStyle(color: base)));
        break;
      }
      if (index > start) {
        spans.add(
          TextSpan(
              text: text.substring(start, index),
              style: TextStyle(color: base)),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + _query.length),
          style: TextStyle(
            color: Colors.black,
            backgroundColor:
                isCurrent ? Colors.orange : Colors.lightGreenAccent,
          ),
        ),
      );
      start = index + _query.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final console = _console;
    final strings = PocketLogScope.stringsOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E1E),
        foregroundColor: Colors.white,
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                decoration: InputDecoration(
                  hintText: strings.searchLogs,
                  hintStyle:
                      TextStyle(color: Colors.white.withValues(alpha: 0.5)),
                  border: InputBorder.none,
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _runSearch(),
              )
            : Text(strings.console),
        actions: [
          if (_searching) ...[
            if (_matches.isNotEmpty)
              Center(
                child: Text(
                  '${_current + 1}/${_matches.length}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            IconButton(
              tooltip: strings.previousMatch,
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: _matches.isEmpty ? null : () => _step(-1),
            ),
            IconButton(
              tooltip: strings.nextMatch,
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: _matches.isEmpty ? null : () => _step(1),
            ),
            IconButton(
              tooltip: strings.closeSearch,
              icon: const Icon(Icons.close),
              onPressed: _closeSearch,
            ),
          ] else ...[
            _LevelMenu(
              console: console,
              onChanged: () {
                if (_query.isNotEmpty) _runSearch();
              },
            ),
            IconButton(
              tooltip: strings.search,
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searching = true),
            ),
            IconButton(
              tooltip: strings.clearConsole,
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                console.clear();
                _closeSearch();
              },
            ),
          ],
        ],
      ),
      floatingActionButton: _showScrollToTop
          ? FloatingActionButton.small(
              tooltip: strings.scrollToNewest,
              onPressed: () => _jumpTo(0),
              child: const Icon(Icons.arrow_upward),
            )
          : null,
      body: ListenableBuilder(
        listenable: Listenable.merge([console.entries, console.minLevel]),
        builder: (context, _) {
          final entries = console.visibleEntries;
          if (entries.isEmpty && console.entries.isNotEmpty) {
            return Center(
              child: Text(
                strings
                    .noLinesAtLevel(strings.levelName(console.minLevel.value)),
                style: const TextStyle(color: Colors.white70),
              ),
            );
          }
          if (entries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  strings.consoleEmpty,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            );
          }
          return ScrollablePositionedList.builder(
            itemCount: entries.length + 1,
            itemScrollController: _scroll,
            itemPositionsListener: _positions,
            itemBuilder: (context, index) {
              if (index == entries.length) {
                return const SafeArea(top: false, child: SizedBox(height: 24));
              }
              final entry = entries[index];
              final isCurrent = _current != -1 && _matches[_current] == index;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                child: Opacity(
                  // Lines from the previous session are dimmed.
                  opacity: entry.restored ? 0.55 : 1,
                  child: SelectableText.rich(
                    TextSpan(
                      style: const TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        fontFamilyFallback: ['Menlo', 'Courier', 'Courier New'],
                      ),
                      children: [
                        TextSpan(
                          text: '[${formatClock(entry.createdAt)}]> ',
                          style: const TextStyle(color: Colors.yellow),
                        ),
                        if (entry.tag case final tag?)
                          TextSpan(
                            text: '[$tag] ',
                            style: const TextStyle(color: Colors.cyanAccent),
                          ),
                        ..._highlight(
                            entry.message, levelColor(entry.level), isCurrent),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// The text colour of a console line at [level].
Color levelColor(PocketLogLevel level) => switch (level) {
      PocketLogLevel.debug => Colors.white54,
      PocketLogLevel.info => Colors.white,
      PocketLogLevel.warning => Colors.amberAccent,
      PocketLogLevel.error => Colors.redAccent,
    };

/// Picks the least serious level the console shows.
class _LevelMenu extends StatelessWidget {
  const _LevelMenu({required this.console, required this.onChanged});

  final PocketLogConsole console;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = PocketLogScope.stringsOf(context);
    return ValueListenableBuilder<PocketLogLevel>(
      valueListenable: console.minLevel,
      builder: (context, min, _) => PopupMenuButton<PocketLogLevel>(
        tooltip: strings.minimumLevel,
        initialValue: min,
        icon: Icon(
          Icons.filter_list_rounded,
          color: min == PocketLogLevel.debug ? null : levelColor(min),
        ),
        onSelected: (level) {
          console.minLevel.value = level;
          onChanged();
        },
        itemBuilder: (_) => [
          for (final level in PocketLogLevel.values)
            CheckedPopupMenuItem(
              value: level,
              checked: level == min,
              child: Text(
                level == PocketLogLevel.debug
                    ? strings.allLevels
                    : strings.levelAndAbove(strings.levelName(level)),
              ),
            ),
        ],
      ),
    );
  }
}
