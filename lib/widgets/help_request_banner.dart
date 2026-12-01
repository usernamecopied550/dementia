import 'package:flutter/material.dart';
import '../services/help_request_service.dart';

class HelpRequestBanner extends StatefulWidget {
  final String patientName;

  const HelpRequestBanner({super.key, required this.patientName});

  @override
  State<HelpRequestBanner> createState() => _HelpRequestBannerState();
}

class _HelpRequestBannerState extends State<HelpRequestBanner> {
  final _service = HelpRequestService();
  late Stream<List<Map<String, dynamic>>> _requests;
  final Set<int> _acknowledging = {};
  static const _red = Color(0xFFD32F2F);

  @override
  void initState() {
    super.initState();
    _requests = _service.watchPendingRequests();
  }

  Future<void> _acknowledge(int id) async {
    if (_acknowledging.contains(id)) return;
    setState(() => _acknowledging.add(id));
    try {
      await _service.acknowledgeRequest(id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not acknowledge request. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _acknowledging.remove(id));
    }
  }

  String _formatTime(dynamic value) {
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return 'Time unavailable';
    final time = TimeOfDay.fromDateTime(date).format(context);
    return '${date.day}/${date.month}/${date.year} at $time';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _requests,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton(
            onPressed: () => setState(() {
              _requests = _service.watchPendingRequests();
            }),
            child: const Text('Could not load help requests. Retry'),
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          );
        }
        final requests = snapshot.data!;
        if (requests.isEmpty) return const SizedBox.shrink();
        return Column(
          children: requests.map((request) {
            final id = (request['id'] as num).toInt();
            final busy = _acknowledging.contains(id);
            return Container(
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: _red),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(children: [
                    Icon(Icons.notifications_active, color: _red),
                    SizedBox(width: 10),
                    Expanded(child: Text('Help requested', style: TextStyle(
                      color: _red, fontSize: 20, fontWeight: FontWeight.bold,
                    ))),
                  ]),
                  const SizedBox(height: 10),
                  Text('${widget.patientName} is requesting your help.',
                      style: const TextStyle(fontSize: 17)),
                  const SizedBox(height: 6),
                  Text('Requested: ${_formatTime(request['created_at'])}'),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _red, foregroundColor: Colors.white),
                    onPressed: busy ? null : () => _acknowledge(id),
                    child: Text(busy ? 'Acknowledging...' : 'Acknowledge'),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
