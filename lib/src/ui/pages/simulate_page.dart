import 'dart:convert';

// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../network/simulator.dart';
import '../pocket_log_theme.dart';
import '../widgets/format.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';

/// Edits the network simulator: offline, a delay for everything, and rules
/// that fake an answer or slow down matching requests.
class PocketLogSimulatePage extends StatelessWidget {
  /// Creates the Simulate page.
  const PocketLogSimulatePage({super.key});

  static const _delays = [0, 500, 1000, 2000, 5000, 10000];

  @override
  Widget build(BuildContext context) {
    final simulator = PocketLogScope.toolOf(context).network.simulator;
    final colors = Theme.of(context).colorScheme;
    final strings = PocketLogScope.stringsOf(context);
    return ListenableBuilder(
      listenable: simulator.changes,
      builder: (context, _) => PocketLogPage(
        title: Text(strings.simulateTitle),
        actions: [
          if (simulator.isActive)
            IconButton(
              tooltip: strings.turnEverythingOff,
              onPressed: simulator.reset,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
        ],
        floatingActionButton: FloatingActionButton.small(
          tooltip: strings.addRule,
          onPressed: () async {
            final rule = await Navigator.of(context).push(
              MaterialPageRoute<PocketLogSimulationRule>(
                builder: (_) => const _RuleEditor(),
              ),
            );
            if (rule != null) simulator.rules.add(rule);
          },
          child: const Icon(Icons.add),
        ),
        slivers: [
          SliverList.list(
            children: [
              SwitchListTile(
                secondary: const IconBadge(
                  icon: Icons.wifi_off_rounded,
                  color: AppleColors.blue,
                ),
                title: Text(strings.offline),
                subtitle: Text(strings.offlineHint),
                value: simulator.offline.value,
                onChanged: (value) => simulator.offline.value = value,
              ),
              ListTile(
                titleAlignment: ListTileTitleAlignment.titleHeight,
                leading: const IconBadge(
                  icon: Icons.hourglass_bottom_rounded,
                  color: AppleColors.orange,
                ),
                title: Text(strings.delayEveryRequest),
                subtitle: Wrap(
                  spacing: 6,
                  children: [
                    for (final ms in _delays)
                      ChoiceChip(
                        label: Text(
                          ms == 0
                              ? strings.none
                              : formatDuration(Duration(milliseconds: ms)),
                        ),
                        selected: simulator.delay.value.inMilliseconds == ms,
                        onSelected: (_) =>
                            simulator.delay.value = Duration(milliseconds: ms),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  strings.rules,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (simulator.rules.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Text(
                    strings.noRules,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
              for (var i = 0; i < simulator.rules.length; i++)
                _RuleTile(index: i, simulator: simulator),
            ],
          ),
        ],
      ),
    );
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({required this.index, required this.simulator});

  final int index;
  final PocketLogSimulator simulator;

  @override
  Widget build(BuildContext context) {
    final rule = simulator.rules[index];
    final strings = PocketLogScope.stringsOf(context);
    return Dismissible(
      key: ObjectKey(rule),
      onDismissed: (_) => simulator.rules.remove(rule),
      child: SwitchListTile(
        title: Text(
          '${rule.method ?? strings.anyMethod}  ${rule.pattern.isEmpty ? strings.everyUrl : rule.pattern}',
        ),
        subtitle: Text(
          strings.ruleSummary?.call(rule) ??
              (rule.label.isEmpty ? strings.doesNothing : rule.label),
        ),
        value: rule.enabled,
        onChanged: (value) {
          simulator.rules
            ..removeAt(index)
            ..insert(index, rule.copyWith(enabled: value));
        },
      ),
    );
  }
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor();

  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  final _pattern = TextEditingController();
  final _status = TextEditingController();
  final _body = TextEditingController();
  String? _method;
  int _delayMs = 0;
  bool _offline = false;

  static const _methods = [null, 'GET', 'POST', 'PUT', 'PATCH', 'DELETE'];
  static const _statuses = [400, 401, 403, 404, 422, 429, 500, 502, 503];

  @override
  void dispose() {
    _pattern.dispose();
    _status.dispose();
    _body.dispose();
    super.dispose();
  }

  /// The body as JSON when it parses, as text otherwise, `null` when empty.
  Object? get _parsedBody {
    final text = _body.text.trim();
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }

  bool get _bodyIsText => _body.text.trim().isNotEmpty && _parsedBody is String;

  void _save() {
    final body = _parsedBody;
    var status = int.tryParse(_status.text.trim());
    // A body is only sent as a fake answer, which needs a status.
    if (body != null && status == null) status = 200;
    Navigator.of(context).pop(
      PocketLogSimulationRule(
        pattern: _pattern.text.trim(),
        method: _method,
        delay: Duration(milliseconds: _delayMs),
        statusCode: status,
        body: body,
        offline: _offline,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = PocketLogScope.stringsOf(context);
    return PocketLogPage(
      title: Text(strings.newRule),
      actions: [
        TextButton(onPressed: _save, child: Text(strings.add)),
      ],
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList.list(
            children: [
              TextField(
                controller: _pattern,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: strings.urlContains,
                  hintText: strings.urlContainsHint,
                ),
              ),
              const SizedBox(height: 16),
              Text(strings.method),
              Wrap(
                spacing: 6,
                children: [
                  for (final method in _methods)
                    ChoiceChip(
                      label: Text(method ?? strings.any),
                      selected: _method == method,
                      onSelected: (_) => setState(() => _method = method),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _status,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: strings.answerWithStatus,
                  hintText: '500',
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final status in _statuses)
                    ActionChip(
                      label: Text('$status'),
                      onPressed: () => setState(() => _status.text = '$status'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: _body,
                builder: (context, _) => TextField(
                  controller: _body,
                  minLines: 2,
                  maxLines: 8,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: InputDecoration(
                    labelText: strings.answerWithBody,
                    hintText: '{"items": []}',
                    helperText:
                        _bodyIsText ? strings.bodyIsText : strings.bodyHint,
                    helperMaxLines: 6,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(strings.extraDelay(
                  formatDuration(Duration(milliseconds: _delayMs)))),
              Slider(
                value: _delayMs.toDouble(),
                max: 10000,
                divisions: 20,
                label: formatDuration(Duration(milliseconds: _delayMs)),
                onChanged: (value) => setState(() => _delayMs = value.round()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.offline),
                subtitle: Text(strings.offlineRuleHint),
                value: _offline,
                onChanged: (value) => setState(() => _offline = value),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
