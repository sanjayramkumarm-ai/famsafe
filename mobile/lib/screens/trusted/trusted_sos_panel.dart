import 'package:flutter/material.dart';
import 'trusted_api.dart';

class TrustedSosState {
  const TrustedSosState({this.loading = false, this.error, this.dispatch, this.cancelled = false, this.message});
  final bool loading, cancelled;
  final String? error, message;
  final SosDispatch? dispatch;
  bool get idle => !loading && error == null && dispatch == null;
}

class TrustedSos {
  static final ValueNotifier<TrustedSosState> state = ValueNotifier(const TrustedSosState());

  /// Fire-and-forget: the existing SOS flow keeps running whatever happens here.
  static void dispatch({double? lat, double? lng, double? acc}) {
    _run(lat, lng, acc);
  }

  static Future<void> _run(double? lat, double? lng, double? acc) async {
    if (state.value.loading) return;
    state.value = const TrustedSosState(loading: true);
    try {
      final d = await TrustedApi.dispatchSos(lat, lng, acc);
      state.value = TrustedSosState(dispatch: d);
    } catch (e) {
      state.value = TrustedSosState(error: 'Trusted contacts: ${TrustedApi.err(e)}');
    }
  }

  static Future<void> cancel() async {
    final cur = state.value;
    final id = cur.dispatch?.alertId;
    if (id == null) return;
    try {
      await TrustedApi.cancelAlert(id);
      state.value = TrustedSosState(
        dispatch: cur.dispatch,
        cancelled: true,
        message: 'Alert cancelled. The location link no longer works.',
      );
    } catch (e) {
      state.value = TrustedSosState(dispatch: cur.dispatch, message: TrustedApi.err(e));
    }
  }
}

String sosStatusLabel(String s) {
  switch (s) {
    case 'sandbox':
      return 'Test mode: not sent';
    case 'sent':
      return 'Sent to carrier, delivery not confirmed';
    case 'delivered':
      return 'Delivered (confirmed)';
    case 'failed':
      return 'Failed to send';
    case 'not_configured':
      return 'SMS not set up';
    default:
      return s;
  }
}

class TrustedSosPanel extends StatelessWidget {
  const TrustedSosPanel({super.key});

  Widget _row(BuildContext context, SosResult r) {
    IconData icon;
    Color color;
    switch (r.status) {
      case 'delivered':
        icon = Icons.check_circle;
        color = const Color(0xFF2E9E6B);
        break;
      case 'sent':
        icon = Icons.schedule_send;
        color = const Color(0xFFE0A100);
        break;
      case 'sandbox':
        icon = Icons.science_outlined;
        color = Colors.grey;
        break;
      default:
        icon = Icons.error;
        color = Theme.of(context).colorScheme.error;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(r.name, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 8),
        Flexible(child: Text(sosStatusLabel(r.status), textAlign: TextAlign.end, style: TextStyle(fontSize: 12, color: color))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TrustedSosState>(
      valueListenable: TrustedSos.state,
      builder: (context, s, _) {
        if (s.idle) return const SizedBox.shrink();
        final d = s.dispatch;
        Widget body;
        if (s.loading) {
          body = const Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 10),
            Text('Alerting trusted contacts...'),
          ]);
        } else if (s.error != null) {
          body = Text(s.error!, style: TextStyle(color: Theme.of(context).colorScheme.error));
        } else if (d == null || d.noRecipients) {
          body = const Text('No verified trusted contacts have SOS alerts turned on. Add and verify one under Profile > Trusted Contacts.');
        } else {
          body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Trusted contacts', style: Theme.of(context).textTheme.titleSmall),
            if (d.mode != 'live') const Text('Test mode: no real messages were sent.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            ...d.results.map((r) => _row(context, r)),
            if (s.message != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(s.message!, style: const TextStyle(fontSize: 12))),
            if (!s.cancelled)
              TextButton(onPressed: TrustedSos.cancel, child: const Text('Cancel alert and revoke location link')),
          ]);
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 220),
            child: Card(child: SingleChildScrollView(padding: const EdgeInsets.all(12), child: body)),
          ),
        );
      },
    );
  }
}