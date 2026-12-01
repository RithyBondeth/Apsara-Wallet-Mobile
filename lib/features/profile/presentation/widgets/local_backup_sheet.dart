import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/extensions/buildcontext_extension.dart';
import '../../../../core/local/local_store.dart';
import '../../../../core/providers/account_session_provider.dart';
import '../../../../core/themes/app_spacing.dart';
import '../../../../shared/widgets/buttons/primary_button.dart';

Future<void> showLocalBackupSheet(
  BuildContext context, {
  bool restoreOnly = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _LocalBackupSheet(restoreOnly: restoreOnly),
);

class _LocalBackupSheet extends ConsumerStatefulWidget {
  const _LocalBackupSheet({this.restoreOnly = false});
  final bool restoreOnly;
  @override
  ConsumerState<_LocalBackupSheet> createState() => _LocalBackupSheetState();
}

class _LocalBackupSheetState extends ConsumerState<_LocalBackupSheet> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  late bool _restore = widget.restoreOnly;
  String? _message;
  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final l = context.l10n;
    if (!_restore &&
        (_password.text.length < 12 || _password.text != _confirm.text)) {
      setState(() => _message = l.localBackupPasswordError);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final store = ref.read(localStoreProvider);
      if (_restore) {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.any,
          allowMultiple: false,
        );
        if (result == null || !mounted) return;
        final picked = result.files.single;
        final path = picked.path;
        if (path == null || await File(path).length() > 25 * 1024 * 1024) {
          throw const FormatException();
        }
        final state = await LocalBackup.decode(
          await File(path).readAsString(),
          _password.text,
        );
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l.localRestoreTitle),
            content: Text(
              l.localRestoreConfirm(
                (state['wallets'] as List).length,
                (state['transactions'] as List).length,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.commonCancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.localRestore),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        await store.restore(state);
        // Rebuild every account dataset, including notifiers which read their
        // adapter only at fetch time. Authentication and identity stay intact.
        ref.read(accountDataRevisionProvider.notifier).state++;
        if (mounted) setState(() => _message = l.localRestoreSuccess);
      } else {
        final encoded = await LocalBackup.encode(
          await store.snapshot(),
          _password.text,
        );
        if (!mounted) return;
        final saved = await FilePicker.platform.saveFile(
          dialogTitle: l.localBackupExport,
          fileName:
              'apsara-wallet-${DateTime.now().toIso8601String().substring(0, 10)}.apsara',
          bytes: Platform.isAndroid || Platform.isIOS
              ? Uint8List.fromList(utf8.encode(encoded))
              : null,
        );
        if (saved != null && !(Platform.isAndroid || Platform.isIOS)) {
          await File(saved).writeAsString(encoded, flush: true);
        }
        if (saved != null && mounted) {
          setState(() => _message = l.localBackupSuccess);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _message = l.localBackupFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.localBackupTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(l.localBackupNotice),
              const SizedBox(height: AppSpacing.lg),
              if (!widget.restoreOnly)
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l.localBackupExport),
                    ),
                    ButtonSegment(value: true, label: Text(l.localRestore)),
                  ],
                  selected: {_restore},
                  onSelectionChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _restore = v.single;
                          _message = null;
                        }),
                ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: l.localBackupPassword),
              ),
              if (!_restore) ...[
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _confirm,
                  enabled: !_busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: l.localBackupConfirmPassword,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              if (_message != null) ...[
                Text(_message!, key: const Key('backup-status')),
                const SizedBox(height: AppSpacing.md),
              ],
              PrimaryButton(
                label: _restore ? l.localRestore : l.localBackupExport,
                loading: _busy,
                onPressed: _run,
              ),
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: Text(l.commonCancel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
