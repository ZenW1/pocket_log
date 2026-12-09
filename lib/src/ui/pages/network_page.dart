// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/observable_list.dart';
import '../../network/network_log_entry.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';
import '../widgets/network_log_tile.dart';
import 'network_detail_page.dart';

/// Every logged request and event, newest first, with search and hiding.
class PocketLogNetworkPage extends StatefulWidget {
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
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListTile(
          leading: Icon(
            Icons.visibility_off_outlined,
            color: Theme.of(sheetContext).colorScheme.error,
          ),
          title: Text('Hide ${entry.key.name}'),
          subtitle: const Text('Hides every entry of this kind'),
          onTap: () {
            logger.hide(entry.key);
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final logger = PocketLogScope.toolOf(context).network;
    final colors = Theme.of(context).colorScheme;
    return PocketLogPage(
      title: TextField(
        controller: _search,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: 'Search',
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
        IconButton(
          tooltip: 'Hidden entries',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const _HiddenLogsPage()),
          ),
          icon: Icon(Icons.filter_alt_off_outlined, color: colors.primary),
        ),
        IconButton(
          tooltip: 'Clear',
          onPressed: logger.clear,
          icon: Icon(Icons.delete_outline_rounded, color: colors.error),
        ),
      ],
      slivers: [
        ListenableBuilder(
          listenable: Listenable.merge([
            logger.logs,
            logger.hiddenKeys,
            _search,
          ]),
          builder: (context, _) {
            final query = _search.text.trim();
            final entries = [
              for (final entry in logger.visibleLogs.reversed)
                if (query.isEmpty || entry.matches(query)) entry,
            ];
            if (entries.isEmpty) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    query.isEmpty ? 'No requests yet' : 'No matches',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              );
            }
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
              sliver: SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return Padding(
                    key: ObjectKey(entry),
                    padding: const EdgeInsets.only(top: 6),
                    child: NetworkLogTile(
                      entry: entry,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              PocketLogNetworkDetailPage(entry: entry),
                        ),
                      ),
                      onLongPress: () => _confirmHide(context, entry),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }
}

class _HiddenLogsPage extends StatelessWidget {
  const _HiddenLogsPage();

  @override
  Widget build(BuildContext context) {
    final logger = PocketLogScope.toolOf(context).network;
    final colors = Theme.of(context).colorScheme;
    return PocketLogPage(
      title: const Text('Hidden Entries'),
      actions: [
        IconButton(
          tooltip: 'Show all',
          onPressed: logger.hiddenKeys.clear,
          icon: Icon(Icons.delete_outline_rounded, color: colors.error),
        ),
      ],
      slivers: [
        ObservableListBuilder<PocketLogKey>(
          list: logger.hiddenKeys,
          builder: (context, keys, _) {
            if (keys.isEmpty) {
              return const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('Nothing hidden')),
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
                    tooltip: 'Show again',
                    onPressed: () => logger.unhide(key),
                    icon: Icon(Icons.close, color: colors.error),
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
