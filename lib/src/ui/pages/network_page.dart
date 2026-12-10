// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/observable_list.dart';
import '../../export/export.dart';
import '../../pocket_log_controller.dart';
import '../../network/network_filter.dart';
import '../../network/network_log_entry.dart';
import '../pocket_log_theme.dart';
import '../widgets/format.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';
import '../widgets/network_log_tile.dart';
import 'network_detail_page.dart';

/// Every logged request and event, newest first, with search and hiding.
class PocketLogNetworkPage extends StatefulWidget {
  /// Creates the Network page.
  const PocketLogNetworkPage({super.key});

  @override
  State<PocketLogNetworkPage> createState() => _PocketLogNetworkPageState();
}

class _PocketLogNetworkPageState extends State<PocketLogNetworkPage> {
  // A private debug primitive, not app feature code: it owns its controller.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _confirmHide(BuildContext context, NetworkLogEntry entry) {
    final logger = PocketLogScope.toolOf(context).network;
    final strings = PocketLogScope.stringsOf(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.visibility_off_outlined),
          title: Text(strings.hide(entry.key.name)),
          subtitle: Text(strings.hidesEveryEntry),
          onTap: () {
            logger.hide(entry.key);
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  void _openDetail(BuildContext context, NetworkLogEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PocketLogNetworkDetailPage(entry: entry),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final logger = PocketLogScope.toolOf(context).network;
    final strings = PocketLogScope.stringsOf(context);
    return PocketLogPage(
      title: TextField(
        controller: _search,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: strings.search,
          isDense: true,
          filled: true,
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(
            borderSide: BorderSide.none,
            borderRadius: BorderRadius.circular(50),
          ),
          suffixIcon: ListenableBuilder(
            listenable: _search,
            builder: (context, _) => _search.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _search.clear,
                  ),
          ),
        ),
      ),
      actions: [
        _ExportMenu(tool: PocketLogScope.toolOf(context)),
        IconButton(
          tooltip: strings.hiddenEntries,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const _HiddenLogsPage()),
          ),
          icon: const Icon(Icons.filter_alt_off_outlined),
        ),
        IconButton(
          tooltip: strings.clear,
          onPressed: logger.clear,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ],
      slivers: [
        ListenableBuilder(
          listenable: Listenable.merge([
            logger.logs,
            logger.hiddenKeys,
            logger.filter,
            _search,
          ]),
          builder: (context, _) {
            final query = _search.text.trim();
            final filter = logger.filter.value;
            final visible = logger.visibleLogs;
            final entries = [
              for (final entry in visible.reversed)
                if ((query.isEmpty || entry.matches(query)) &&
                    filter.accepts(entry))
                  entry,
            ];
            final header = _FilterBar(
              all: visible,
              shown: entries,
              filter: filter,
              onChanged: (value) => logger.filter.value = value,
              onOpen: (entry) => _openDetail(context, entry),
            );
            if (entries.isEmpty) {
              return SliverMainAxisGroup(
                slivers: [
                  if (visible.isNotEmpty) SliverToBoxAdapter(child: header),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        visible.isEmpty
                            ? strings.noRequests
                            : strings.noMatches,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],
              );
            }
            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(child: header),
                SliverPadding(
                  // An inset grouped list, as in iOS Settings.
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  sliver: SliverList.separated(
                    itemCount: entries.length,
                    separatorBuilder: (context, _) => ColoredBox(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerLowest,
                      child: const Divider(indent: 16),
                    ),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      const radius = Radius.circular(12);
                      return ClipRRect(
                        key: ObjectKey(entry),
                        borderRadius: BorderRadius.vertical(
                          top: index == 0 ? radius : Radius.zero,
                          bottom: index == entries.length - 1
                              ? radius
                              : Radius.zero,
                        ),
                        child: ColoredBox(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLowest,
                          child: NetworkLogTile(
                            entry: entry,
                            onTap: () => _openDetail(context, entry),
                            onLongPress: () => _confirmHide(context, entry),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Copy or share the log as HAR or JSON.
class _ExportMenu extends StatelessWidget {
  const _ExportMenu({required this.tool});

  final PocketLog tool;

  Future<void> _run(BuildContext context, String action) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final strings = PocketLogScope.stringsOf(context);
    void say(String text) => messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    final PocketLogExportFile file =
        action.endsWith('har') ? tool.exportHar() : tool.exportJson();
    try {
      if (action.startsWith('share')) {
        await tool.onExport!(file);
      } else {
        await Clipboard.setData(ClipboardData(text: file.content));
        say(strings.copied(file.name));
      }
    } catch (error) {
      say(strings.exportFailed(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canShare = tool.onExport != null;
    final strings = PocketLogScope.stringsOf(context);
    return PopupMenuButton<String>(
      tooltip: strings.export,
      icon: const Icon(Icons.ios_share_rounded),
      onSelected: (action) => _run(context, action),
      itemBuilder: (_) => [
        if (canShare) ...[
          PopupMenuItem(value: 'share_har', child: Text(strings.shareAsHar)),
          PopupMenuItem(value: 'share_json', child: Text(strings.shareAsJson)),
          const PopupMenuDivider(),
        ],
        PopupMenuItem(value: 'copy_har', child: Text(strings.copyAsHar)),
        PopupMenuItem(value: 'copy_json', child: Text(strings.copyAsJson)),
      ],
    );
  }
}

/// The summary line and filter chips above the list.
class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.all,
    required this.shown,
    required this.filter,
    required this.onChanged,
    required this.onOpen,
  });

  final List<NetworkLogEntry> all;
  final List<NetworkLogEntry> shown;
  final PocketLogNetworkFilter filter;
  final ValueChanged<PocketLogNetworkFilter> onChanged;
  final ValueChanged<NetworkLogEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final methods = <String>{
      for (final entry in all)
        if (entry is HttpLogEntry) entry.method,
      ...filter.methods,
    }.toList()
      ..sort();
    final hosts = <String>{
      for (final entry in all) PocketLogNetworkFilter.hostOf(entry),
      ...filter.hosts,
    }.where((host) => host.isNotEmpty).toList()
      ..sort();
    final stats = PocketLogNetworkStats.of(shown);
    final strings = PocketLogScope.stringsOf(context);
    final style = TextStyle(
      fontSize: 12,
      color: colors.onSurfaceVariant,
      fontFeatures: tabularFigures,
    );

    Widget chip(String label, bool selected, VoidCallback onTap,
            {Color? tint}) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilterChip(
            label: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? colors.onPrimary : colors.onSurface,
                  ),
            ),
            selected: selected,
            onSelected: (_) => onTap(),
            selectedColor: tint ?? colors.primary,
            side: BorderSide.none,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.zero,
          ),
        );

    final slowest = stats.slowest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                shown.length == all.length
                    ? strings.entryCount(stats.count)
                    : strings.someOf(stats.count, all.length),
                style: style,
              ),
              if (stats.failed > 0)
                Text(strings.failedCount(stats.failed),
                    style: style.copyWith(color: colors.error)),
              if (stats.pending > 0)
                Text(strings.pendingCount(stats.pending), style: style),
              if (stats.average case final average?)
                Text(strings.average(formatDuration(average)), style: style),
              if (stats.median case final median?)
                Text(strings.median(formatDuration(median)), style: style),
              if (slowest != null)
                InkWell(
                  onTap: () => onOpen(slowest),
                  child: Text(
                    strings.slowest(formatDuration(
                        PocketLogNetworkStats.durationOf(slowest)!)),
                    style: style.copyWith(color: colors.primary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      chip(
                        strings.errorsFilter,
                        filter.errorsOnly,
                        () => onChanged(
                            filter.copyWith(errorsOnly: !filter.errorsOnly)),
                        tint: colors.error,
                      ),
                      chip(
                        strings.pendingFilter,
                        filter.pendingOnly,
                        () => onChanged(
                            filter.copyWith(pendingOnly: !filter.pendingOnly)),
                      ),
                      for (final method in methods)
                        chip(
                          method,
                          filter.methods.contains(method),
                          () => onChanged(filter.copyWith(
                            methods: PocketLogNetworkFilter.toggled(
                                filter.methods, method),
                          )),
                        ),
                      if (hosts.length > 1)
                        for (final host in hosts)
                          chip(
                            host,
                            filter.hosts.contains(host),
                            () => onChanged(filter.copyWith(
                              hosts: PocketLogNetworkFilter.toggled(
                                  filter.hosts, host),
                            )),
                          ),
                    ],
                  ),
                ),
              ),
              if (!filter.isEmpty)
                IconButton(
                  tooltip: strings.clearFilters,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.filter_alt_off, size: 18),
                  onPressed: () => onChanged(const PocketLogNetworkFilter()),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HiddenLogsPage extends StatelessWidget {
  const _HiddenLogsPage();

  @override
  Widget build(BuildContext context) {
    final logger = PocketLogScope.toolOf(context).network;
    final strings = PocketLogScope.stringsOf(context);
    return PocketLogPage(
      title: Text(strings.hiddenEntriesTitle),
      actions: [
        IconButton(
          tooltip: strings.showAll,
          onPressed: logger.hiddenKeys.clear,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ],
      slivers: [
        ObservableListBuilder<PocketLogKey>(
          list: logger.hiddenKeys,
          builder: (context, keys, _) {
            if (keys.isEmpty) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text(strings.nothingHidden)),
              );
            }
            return SliverList.builder(
              itemCount: keys.length,
              itemBuilder: (context, index) {
                final key = keys[index];
                return ListTile(
                  leading: Icon(NetworkLogTile.iconFor(key.type)),
                  title: Text(key.name),
                  subtitle: key.host == null ? null : Text(key.host!),
                  trailing: IconButton(
                    tooltip: strings.showAgain,
                    onPressed: () => logger.unhide(key),
                    icon: const Icon(Icons.close),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}
