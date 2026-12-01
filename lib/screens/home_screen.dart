import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/colors.dart';
import '../widgets/caregiver_widgets.dart';
import 'family_screen.dart';
import 'welcome_screen.dart';
import 'patient_pairing_screen.dart';
import '../services/pairing_service.dart';
import '../services/help_request_service.dart';
import 'dart:async';
import 'tasks_screen.dart';

/// Patient home: greeting, next thing to do, 2 big buttons, help button.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _db = Supabase.instance.client;

  static const _red = Color(0xFFD32F2F);

  Map<String, dynamic>? _next;
  int _total = 0;
  int _done = 0;
  bool _loading = true;
  bool _taskError = false;
  bool _refreshing = false;
  bool _marking = false;
  List<Map<String, dynamic>> _pending = [];
  final _pairing = PairingService();
  late Future<String?> _linkedCaregiver;
  Timer? _timer;
  final Set<String> _shownReminders = {};
  bool _reminderShowing = false;

  final _helpService = HelpRequestService();
  bool _sendingHelp = false;

  String? _helpStatus;
  StreamSubscription<List<Map<String, dynamic>>>? _helpSubscription;
  Timer? _helpStatusTimer;

  static const _greenDuration = Duration(minutes: 15);

  static const _days = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday',
    'Friday', 'Saturday', 'Sunday',
  ];
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    _linkedCaregiver = _pairing.getLinkedPersonName('patient');

    WidgetsBinding.instance.addPostFrameCallback((_) => _load());

    _timer = Timer.periodic(
      const Duration(minutes: 1),
          (_) => _load(),
    );

    _watchHelpStatus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _helpSubscription?.cancel();
    _helpStatusTimer?.cancel();
    super.dispose();
  }

  String get _today {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  String get _greeting => 'Hello!';

  String get _dateText {
    final d = DateTime.now();
    return '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
  }

  String _time(dynamic t) {
    final s = (t ?? '').toString();
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  Future<void> _load() async {
    if (!mounted || _refreshing) return;
    final uid = _db.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    _refreshing = true;
    // Tasks
    try {
      final tasks = List<Map<String, dynamic>>.from(await _db
          .from('tasks')
          .select()
          .eq('patient_id', uid)
          .or('is_recurring.eq.true,scheduled_date.eq.$_today')
          .order('scheduled_time', ascending: true));

      final doneRows = await _db
          .from('task_completions')
          .select('task_id')
          .eq('patient_id', uid)
          .eq('completed_date', _today);

      final doneIds =
      doneRows.map<int>((r) => (r['task_id'] as num).toInt()).toSet();

      final pending = tasks
          .where((t) => !doneIds.contains((t['id'] as num).toInt()))
          .toList();

      _total = tasks.length;
      _done = tasks.length - pending.length;
      _pending = pending;
      _next = pending.isEmpty ? null : pending.first;
      _taskError = false;
    } catch (_) {
      _next = null;
      _pending = [];
      _total = 0;
      _done = 0;
      _taskError = true;
    }

    _refreshing = false;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _linkedCaregiver = _pairing.getLinkedPersonName('patient');
    });
    _checkReminders();
  }

  DateTime? _scheduledTime(Map<String, dynamic> task) {
    final parts = (task['scheduled_time'] ?? '').toString().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  Future<void> _checkReminders() async {
    if (!mounted || _reminderShowing || _marking || _sendingHelp ||
        ModalRoute.of(context)?.isCurrent != true) return;
    final now = DateTime.now();
    for (final task in _pending) {
      final scheduled = _scheduledTime(task);
      if (scheduled == null) continue;
      final difference = now.difference(scheduled);
      final key = "${task['id']}-$_today";
      if (difference.isNegative || difference.inMinutes >= 5 ||
          _shownReminders.contains(key)) continue;
      _shownReminders.add(key);
      _reminderShowing = true;
      try {
        final viewTasks = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Activity Reminder'),
            content: Text("It's time for your activity:\\n\\n${task['title']}",
                style: const TextStyle(fontSize: 22)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Dismiss'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text("View Today's Tasks"),
              ),
            ],
          ),
        );
        if (viewTasks == true && mounted) {
          await Navigator.push(context,
              MaterialPageRoute(builder: (_) => const TasksScreen()));
          await _load();
        }
      } finally {
        _reminderShowing = false;
      }
      break;
    }
  }

  Widget _connectionBanner() {
    return FutureBuilder<String?>(
      future: _linkedCaregiver,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) return const LinearProgressIndicator();
        if (snapshot.hasError) {
          return TextButton(
            onPressed: () => setState(() {
              _linkedCaregiver = _pairing.getLinkedPersonName('patient');
            }),
            child: const Text('Could not load caregiver. Retry'),
          );
        }
        final name = snapshot.data;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.lightBlue,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(name == null ? 'No caregiver linked' : 'Your caregiver: $name',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (name == null)
                FilledButton(
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const PatientPairingScreen()));
                    if (!mounted) return;
                    await _load();
                  },
                  child: const Text('Link a Caregiver'),
                )
              else
                const Text('Connected', style: TextStyle(color: Colors.green)),
            ],
          ),
        );
      },
    );
  }

  Widget _overdueBanner() {
    final now = DateTime.now();
    final count = _pending.where((task) {
      final time = _scheduledTime(task);
      return time != null && time.isBefore(now);
    }).length;
    if (count == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0D6),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Text(count == 1 ? '1 overdue activity' : '$count overdue activities',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    );
  }

  Future<void> _markDone() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null || _next == null || _marking || _refreshing) return;

    setState(() => _marking = true);

    try {
      await _db.from('task_completions').insert({
        'task_id': (_next!['id'] as num).toInt(),
        'patient_id': uid,
        'completed_date': _today,
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not confirm completion. Refresh and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _marking = false);
    }

    await _load();
  }
  void _watchHelpStatus() {
    _helpSubscription = _helpService.watchPatientRequests().listen(
          (requests) {
        if (!mounted) return;

        _helpStatusTimer?.cancel();

        final hasPending = requests.any(
              (request) => request['acknowledged_at'] == null,
        );

        if (hasPending) {
          setState(() => _helpStatus = 'waiting');
          return;
        }

        if (requests.isEmpty) {
          setState(() => _helpStatus = null);
          return;
        }

        final acknowledgedAt = DateTime.tryParse(
          requests.first['acknowledged_at'].toString(),
        );

        if (acknowledgedAt == null) {
          setState(() => _helpStatus = null);
          return;
        }

        final elapsed = DateTime.now()
            .toUtc()
            .difference(acknowledgedAt.toUtc());

        if (elapsed < _greenDuration) {
          setState(() => _helpStatus = 'acknowledged');

          final remaining = elapsed.isNegative
              ? _greenDuration
              : _greenDuration - elapsed;

          _helpStatusTimer = Timer(remaining, () {
            if (mounted) {
              setState(() => _helpStatus = null);
            }
          });
        } else {
          setState(() => _helpStatus = null);
        }
      },
      onError: (Object error) {
        if (!mounted) return;

        _helpStatusTimer?.cancel();
        setState(() => _helpStatus = 'unknown');
      },
    );
  }

  Future<void> _askForHelp() async {
    if (_sendingHelp) return;
    setState(() => _sendingHelp = true);
    try {
      final caregiver = await _pairing.getLinkedPersonName('patient');
      if (!mounted) return;
      if (caregiver == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Link a caregiver first.')),
        );
        return;
      }
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Ask for help?'),
          content: Text('Send a help request to $caregiver? They will see it when Companion is open.',
              style: const TextStyle(fontSize: 20)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
                style: FilledButton.styleFrom(backgroundColor: _red),
                child: const Text('Send request')),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      await _helpService.sendHelpRequest();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Request sent'),
          content: const Text('Your request has been saved. Your caregiver may not have seen it yet.',
              style: TextStyle(fontSize: 20)),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'))],
        ),
      );
    } catch (e) {
      if (!mounted) return;

      if (e.toString().contains('HELP_REQUEST_PENDING')) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Request already sent'),
            content: const Text(
              'You already have a help request waiting for your caregiver.',
              style: TextStyle(fontSize: 20),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not confirm your request was sent. Check your connection.',
            ),
          ),
        );
      }
    }
    finally {
      if (mounted) setState(() => _sendingHelp = false);
    }
  }

  Future<void> _logout() async {
    try {
      await _db.auth.signOut();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const WelcomeScreen()),
            (route) => false,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not log out. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.grey,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: CircleIconButton(
                  icon: Icons.logout_rounded,
                  tooltip: 'Log out',
                  onPressed: _logout,
                ),
              ),
              const SizedBox(height: 8),
              _hero(),
              const SizedBox(height: 14),
              _connectionBanner(),
              const SizedBox(height: 20),
              _overdueBanner(),
              _nextCard(),
              const SizedBox(height: 20),
              _BigButton(
                imagePath: 'assets/images/calendar.png',
                label: 'My tasks',
                iconBg: AppColors.lightGreen,
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const TasksScreen()),
                  );
                  _load(); // refresh after ticking tasks
                },
              ),
              const SizedBox(height: 14),
              _BigButton(
                imagePath: 'assets/images/family.png',
                label: 'My family',
                iconBg: AppColors.lightBlue,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const FamilyScreen()),
                ),
              ),
              const SizedBox(height: 14),
              _helpButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _helpButton() {
    final waiting = _helpStatus == 'waiting';
    final acknowledged = _helpStatus == 'acknowledged';
    final unknown = _helpStatus == 'unknown';

    final color = acknowledged
        ? AppColors.green
        : waiting
        ? const Color(0xFF98600F)
        : _red;

    final icon = acknowledged
        ? Icons.check_circle_rounded
        : waiting
        ? Icons.schedule_rounded
        : Icons.notifications_active_rounded;

    final title = acknowledged
        ? 'Request acknowledged'
        : waiting
        ? 'Request sent'
        : 'I need help';

    final subtitle = _sendingHelp
        ? 'Please wait...'
        : unknown
        ? 'Status unavailable. Tap to request help'
        : acknowledged
        ? 'Tap if you need help again'
        : waiting
        ? 'Waiting for your caregiver'
        : 'Notify your caregiver';

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(26),
      elevation: 3,
      shadowColor: color.withOpacity(0.4),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: (_sendingHelp || waiting) ? null : _askForHelp,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: 36,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.deepBlue,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _greeting,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _dateText,
            style: const TextStyle(fontSize: 19, color: Colors.white70),
          ),
          if (_total > 0) ...[
            const SizedBox(height: 20),
            Text(
              '$_done of $_total done today',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _done / _total,
                minHeight: 12,
                backgroundColor: Colors.white24,
                color: AppColors.progressGreen,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _nextCard() {
    Widget child;

    if (_loading) {
      child = const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_taskError) {
      child = const Text("Could not load activities. Pull down to retry.");
    } else if (_next == null) {
      child = Row(
        children: [
          const IconBadge(
            icon: Icons.celebration_rounded,
            size: 64,
            background: AppColors.lightGreen,
            color: AppColors.green,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              _total == 0 ? 'Nothing planned today' : 'All done for today!',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      );
    } else {
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'NEXT',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            (_next!['title'] ?? '').toString(),
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.schedule_rounded,
                  color: AppColors.deepBlue, size: 24),
              const SizedBox(width: 6),
              Text(
                _time(_next!['scheduled_time']),
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 64,
            child: FilledButton.icon(
              onPressed: _marking || _refreshing ? null : _markDone,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.lightGreen,
                foregroundColor: AppColors.greenText,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
              ),
              icon: const Icon(Icons.check_rounded, size: 30),
              label: const Text(
                'I did it',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
      ),
      child: child,
    );
  }
}

/// Big white button with a sticker in a coloured square.
class _BigButton extends StatelessWidget {
  final String imagePath;
  final String label;
  final Color iconBg;
  final VoidCallback onTap;

  const _BigButton({
    required this.imagePath,
    required this.label,
    required this.iconBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Image.asset(imagePath, fit: BoxFit.contain),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  size: 36, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
