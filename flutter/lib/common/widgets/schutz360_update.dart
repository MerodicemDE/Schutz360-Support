import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../common.dart';
import '../../models/platform_model.dart';

// Version discovery only. No installation or execution of downloaded code.
const _api = 'https://api.github.com/repos/MerodicemDE/Schutz360-Support/releases/latest';
const _prefix = 'https://github.com/MerodicemDE/Schutz360-Support/releases/tag/';
const _disable = 'schutz360-disable-update-check';
List<int>? schutz360VersionParts(String tag) {
  final m = RegExp(r'^v(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})$').firstMatch(tag);
  return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}
bool schutz360IsNewer(String installed, String candidate) {
  final a = schutz360VersionParts(installed), b = schutz360VersionParts(candidate);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return b[i] > a[i];
  }
  return false;
}
String? schutz360ReadLatestTag(Object? data, String installed) {
  if (data is! Map<String, dynamic> || data['draft'] != false || data['prerelease'] != false) return null;
  final tag = data['tag_name'];
  if (tag is! String || !schutz360IsNewer(installed, tag) || data['html_url'] != '$_prefix$tag') return null;
  return tag;
}
class _UpdateState {
  const _UpdateState({this.tag, this.busy = false, this.checked = false, this.failed = false});
  final String? tag;
  final bool busy, checked, failed;
}
final _state = ValueNotifier<_UpdateState>(const _UpdateState());
bool _checking = false;
DateTime? _lastAttempt;
bool get _enabled => bind.mainGetLocalOption(key: _disable) != 'Y';

Future<void> _check({bool manual = false}) async {
  if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS || _checking ||
      schutz360VersionParts(schutz360ReleaseVersion) == null) return;
  if (!manual && (!_enabled || (_lastAttempt != null &&
      DateTime.now().difference(_lastAttempt!) < const Duration(hours: 24)))) return;
  _checking = true;
  _lastAttempt = DateTime.now();
  _state.value = const _UpdateState(busy: true);
  final client = http.Client();
  try {
    final request = http.Request('GET', Uri.parse(_api))
      ..followRedirects = false
      ..headers['Accept'] = 'application/vnd.github+json';
    final response = await client.send(request).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw StateError('Release check failed');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 15))) {
      if (bytes.length + chunk.length > 1024 * 1024) throw StateError('Response too large');
      bytes.addAll(chunk);
    }
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map<String, dynamic> || data['draft'] != false ||
        data['prerelease'] != false || data['tag_name'] is! String ||
        schutz360VersionParts(data['tag_name'] as String) == null ||
        data['html_url'] != _prefix + (data['tag_name'] as String)) {
      throw StateError('Unexpected release response');
    }
    _state.value = _UpdateState(tag: schutz360ReadLatestTag(data, schutz360ReleaseVersion), checked: true);
  } catch (_) {
    _state.value = const _UpdateState(failed: true);
  } finally {
    client.close();
    _checking = false;
  }
}
class Schutz360UpdatePanel extends StatefulWidget {
  const Schutz360UpdatePanel({super.key, this.compact = false});
  final bool compact;
  @override
  State<Schutz360UpdatePanel> createState() => _Schutz360UpdatePanelState();
}
class _Schutz360UpdatePanelState extends State<Schutz360UpdatePanel> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    if (!kIsWeb && widget.compact) {
      _timer = Timer.periodic(const Duration(minutes: 15), (_) => _check());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_check());
      });
    }
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) return const SizedBox.shrink();
    final de = Localizations.localeOf(context).languageCode == 'de';
    String tr(String german, String english) => de ? german : english;
    return ValueListenableBuilder<_UpdateState>(
      valueListenable: _state,
      builder: (context, state, _) {
        if (widget.compact && (state.tag == null || !_enabled)) return const SizedBox.shrink();
        final tag = state.tag;
        return Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.compact)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Automatisch nach Updates suchen', 'Automatically check for updates')),
                  subtitle: Text(tr('Beim Start und alle 24 Stunden, solange die App geöffnet ist.',
                    'On startup and every 24 hours while the app is open.')),
                  value: _enabled,
                  onChanged: (value) async {
                    await bind.mainSetLocalOption(key: _disable, value: value ? 'N' : 'Y');
                    if (!mounted) return;
                    setState(() {});
                    if (value) unawaited(_check(manual: true));
                  },
                ),
              if (tag != null) ...[
                Text(tr('Schutz360 $tag verfügbar', 'Schutz360 $tag available'),
                  style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(tr('Installation nach Ihrer Bestätigung.', 'Installation requires your confirmation.')),
                TextButton.icon(
                  icon: const Icon(Icons.download),
                  label: Text(tr('Update herunterladen', 'Download update')),
                  onPressed: () async {
                    final ok = await launchUrl(Uri.parse('$_prefix$tag'), mode: LaunchMode.externalApplication);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                        content: Text(tr('Downloadseite konnte nicht geöffnet werden.', 'Could not open the download page.'))));
                    }
                  },
                ),
              ] else if (!widget.compact && state.checked)
                Text(tr('Keine neuere Version verfügbar.', 'No newer version available.')),
              if (!widget.compact && state.failed)
                Text(tr('Update-Prüfung fehlgeschlagen.', 'Update check failed.')),
              if (!widget.compact)
                OutlinedButton.icon(
                  onPressed: state.busy ? null : () => _check(manual: true),
                  icon: const Icon(Icons.refresh),
                  label: Text(state.busy ? tr('Wird geprüft …', 'Checking …') : tr('Nach Updates suchen', 'Check for updates')),
                ),
            ],
          ),
        );
      },
    );
  }
}
