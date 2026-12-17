import 'dart:convert';

import 'package:dzmarket/src/services/app_error_service.dart';
import 'package:dzmarket/src/services/i18n.dart';
import 'package:dzmarket/src/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AppErrorsPage extends StatefulWidget {
  const AppErrorsPage({super.key});

  @override
  State<AppErrorsPage> createState() => _AppErrorsPageState();
}

class _AppErrorsPageState extends State<AppErrorsPage> {
  static const _activeWindow = Duration(hours: 48);
  late Future<_AppErrorsSnapshot> _future;
  final _dateFmt = DateFormat('dd/MM HH:mm');

  @override
  void initState() {
    super.initState();
    _future = _loadErrors();
  }

  Future<_AppErrorsSnapshot> _loadErrors() async {
    final response = await supabase
        .from('app_errors')
        .select('id,user_id,message,stack,context,platform,created_at')
        .order('created_at', ascending: false)
        .limit(600);
    final rows = List<Map<String, dynamic>>.from(response as List);
    return _partitionErrors(rows);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _loadErrors();
    });
    await _future;
  }

  Map<String, dynamic> _parseContext(dynamic raw) {
    if (raw is Map) {
      return raw.cast<String, dynamic>();
    }
    return const {};
  }

  _AppErrorsSnapshot _partitionErrors(List<Map<String, dynamic>> rows) {
    final active = <Map<String, dynamic>>[];
    final archive = <Map<String, dynamic>>[];
    final seenFingerprints = <String>{};
    final cutoff = DateTime.now().subtract(_activeWindow);

    for (final row in rows) {
      final context = _parseContext(row['context']);
      final fingerprint = _fingerprint(row, context);
      final createdAt = _parseDate(row['created_at']);
      final isRecent = createdAt != null && createdAt.isAfter(cutoff);
      if (_isArchivedContext(context)) {
        archive.add(row);
        continue;
      }
      if (!isRecent) {
        archive.add(row);
        continue;
      }
      if (seenFingerprints.add(fingerprint)) {
        active.add(row);
      } else {
        archive.add(row);
      }
    }

    return _AppErrorsSnapshot(
      active: active,
      archive: archive.take(30).toList(growable: false),
    );
  }

  String _fingerprint(Map<String, dynamic> row, Map<String, dynamic> context) {
    final message = (row['message']?.toString() ?? '').trim().toLowerCase();
    final platform = (row['platform']?.toString() ?? '').trim().toLowerCase();
    final code = (context['code']?.toString() ?? '').trim().toLowerCase();
    return '$platform|$message|$code';
  }

  bool _isArchivedContext(Map<String, dynamic> context) {
    final status = (context['status']?.toString() ?? '').toLowerCase();
    final boolFlags = <dynamic>[
      context['resolved'],
      context['archived'],
      context['fixed'],
      context['is_resolved'],
    ];
    final hasTrueFlag = boolFlags.any((value) {
      if (value is bool) return value;
      if (value is String) {
        final lowered = value.toLowerCase();
        return lowered == 'true' || lowered == '1' || lowered == 'yes';
      }
      if (value is num) return value != 0;
      return false;
    });
    return hasTrueFlag || status == 'resolved' || status == 'fixed';
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toLocal();
    return DateTime.tryParse(raw.toString())?.toLocal();
  }

  void _showDetails(BuildContext context, Map<String, dynamic> row) {
    final ctx = _parseContext(row['context']);
    final stack = row['stack']?.toString();
    final message = row['message']?.toString() ?? '-';
    final platform = row['platform']?.toString() ?? '-';
    final userId = row['user_id']?.toString() ?? '-';
    final createdAt = _parseDate(row['created_at']);
    final prettyContext = const JsonEncoder.withIndent(
      '  ',
    ).convert(ctx.isEmpty ? {} : ctx);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.tr(sheetContext, 'admin.errors_view_details'),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text(message),
                const SizedBox(height: 12),
                Text('${L10n.tr(sheetContext, 'admin.errors_user')}: $userId'),
                Text(
                  '${L10n.tr(sheetContext, 'admin.errors_platform')}: $platform',
                ),
                if (createdAt != null)
                  Text(
                    '${L10n.tr(sheetContext, 'admin.errors_time')}: ${_dateFmt.format(createdAt)}',
                  ),
                const SizedBox(height: 12),
                Text(
                  L10n.tr(sheetContext, 'admin.errors_context'),
                  style: Theme.of(sheetContext).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                SelectableText(prettyContext),
                if (stack != null && stack.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    L10n.tr(sheetContext, 'admin.errors_stack'),
                    style: Theme.of(sheetContext).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  SelectableText(stack),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmpty(BuildContext context, String text) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Center(child: Text(text)),
      ],
    );
  }

  Widget _buildErrorsList(
    BuildContext context,
    List<Map<String, dynamic>> rows, {
    required String emptyKey,
  }) {
    if (rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: _buildEmpty(context, L10n.tr(context, emptyKey)),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        itemCount: rows.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final row = rows[index];
          final ctx = _parseContext(row['context']);
          final message = row['message']?.toString() ?? '-';
          final isNetwork =
              AppErrorService.isNetworkFailure(message) ||
              ctx['kind'] == 'network';
          final isFatal = ctx['fatal'] == true && !isNetwork;
          final platform = row['platform']?.toString() ?? '-';
          final uid =
              row['user_id']?.toString() ??
              L10n.tr(context, 'admin.errors_unknown_user');
          final createdAt = _parseDate(row['created_at']);
          final timeLabel = createdAt == null
              ? '-'
              : _dateFmt.format(createdAt);
          return ListTile(
            leading: Icon(
              isFatal
                  ? Icons.error_outline
                  : isNetwork
                  ? Icons.wifi_off_outlined
                  : Icons.bug_report_outlined,
              color: isFatal ? Theme.of(context).colorScheme.error : null,
            ),
            title: Text(message),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${L10n.tr(context, 'admin.errors_user')}: $uid'),
                Text('${L10n.tr(context, 'admin.errors_platform')}: $platform'),
                Text('${L10n.tr(context, 'admin.errors_time')}: $timeLabel'),
                if (isNetwork) Text(L10n.tr(context, 'admin.errors_network')),
                if (isFatal)
                  Text(
                    L10n.tr(context, 'admin.errors_fatal'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showDetails(context, row),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(L10n.tr(context, 'admin.errors_title'))),
        body: Center(child: Text(L10n.tr(context, 'profile.login_required'))),
      );
    }

    return FutureBuilder<_AppErrorsSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        final activeCount = snapshot.data?.active.length ?? 0;
        final archiveCount = snapshot.data?.archive.length ?? 0;

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(L10n.tr(context, 'admin.errors_title')),
              bottom: TabBar(
                tabs: [
                  Tab(
                    text:
                        '${L10n.tr(context, 'admin.errors_current')} ($activeCount)',
                  ),
                  Tab(
                    text:
                        '${L10n.tr(context, 'admin.errors_archive')} ($archiveCount)',
                  ),
                ],
              ),
            ),
            body: Builder(
              builder: (context) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: _buildEmpty(
                      context,
                      L10n.tr(
                        context,
                        'common.error_with',
                        params: {'error': snapshot.error.toString()},
                      ),
                    ),
                  );
                }
                final data =
                    snapshot.data ??
                    const _AppErrorsSnapshot(active: [], archive: []);
                return TabBarView(
                  children: [
                    _buildErrorsList(
                      context,
                      data.active,
                      emptyKey: 'admin.errors_empty',
                    ),
                    _buildErrorsList(
                      context,
                      data.archive,
                      emptyKey: 'admin.errors_archive_empty',
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _AppErrorsSnapshot {
  const _AppErrorsSnapshot({required this.active, required this.archive});

  final List<Map<String, dynamic>> active;
  final List<Map<String, dynamic>> archive;
}
