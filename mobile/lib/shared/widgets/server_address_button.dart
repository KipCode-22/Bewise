import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/server_address.dart';
import '../../core/l10n/app_strings.dart';

/// « Serveur : 192.168.1.20:8000 » en bas de l'écran de connexion. Le toucher permet de changer l'adresse, et de
/// vérifier qu'un serveur beWise y répond avant de l'enregistrer.
class ServerAddressButton extends ConsumerWidget {
  const ServerAddressButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final address = ref.watch(serverAddressProvider);
    final shown = address.replaceFirst(RegExp(r'^https?://'), '');
    return TextButton.icon(
      onPressed: () => showDialog<void>(context: context, builder: (_) => const _ServerAddressDialog()),
      icon: const Icon(Icons.dns_outlined, size: 18),
      label: Text(t.serverLabel(shown), overflow: TextOverflow.ellipsis),
      style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}

class _ServerAddressDialog extends ConsumerStatefulWidget {
  const _ServerAddressDialog();

  @override
  ConsumerState<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends ConsumerState<_ServerAddressDialog> {
  late final _controller = TextEditingController(text: ref.read(serverAddressProvider));
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    final url = normalizeServerAddress(_controller.text);
    if (url == null) {
      setState(() => _error = t.serverInvalid);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final reachable = await ref.read(serverCheckProvider)(url);
    if (!mounted) return;
    if (!reachable) {
      setState(() {
        _checking = false;
        _error = t.serverUnreachable;
      });
      return;
    }
    await ref.read(serverAddressProvider.notifier).set(url);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.serverSaved)));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return AlertDialog(
      title: Text(t.serverTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.serverHelp, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: t.serverFieldLabel,
                hintText: 'http://192.168.1.20:8000',
                errorText: _error,
                errorMaxLines: 4,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.cancel)),
        FilledButton(
          onPressed: _checking ? null : _save,
          child: _checking
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(t.serverCheckAndSave),
        ),
      ],
    );
  }
}
