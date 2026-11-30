import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/colors.dart';
import '../widgets/caregiver_widgets.dart';

/// Caregiver's view of the patient profile (with editing).
class PatientInfoScreen extends StatefulWidget {
  final VoidCallback? onOpenContacts;

  const PatientInfoScreen({super.key, this.onOpenContacts});

  @override
  State<PatientInfoScreen> createState() => _PatientInfoScreenState();
}

class _PatientInfoScreenState extends State<PatientInfoScreen> {
  late Future<Map<String, dynamic>?> _profileFuture;

  static const _red = Color(0xFFD32F2F);
  static const _lightRed = Color(0xFFFDECEC);

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _profileFuture = _load();
  }

  Future<Map<String, dynamic>?> _load() async {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return null;
    final link = await db
        .from('caregiver_patients')
        .select('patient_id')
        .eq('caregiver_id', uid)
        .limit(1)
        .maybeSingle();
    if (link == null) return null;
    final patientId = link['patient_id'] as String;

    final profile = await db
        .from('profiles')
        .select('full_name, age, condition')
        .eq('id', patientId)
        .single();

    final contacts = await db
        .from('contacts')
        .select('id')
        .eq('patient_id', patientId);

    // Latest help request (if any)
    Map<String, dynamic>? lastHelp;
    try {
      lastHelp = await db
          .from('help_requests')
          .select('created_at, acknowledged_at')
          .eq('patient_id', patientId)
          .eq('caregiver_id', uid)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
    } catch (_) {
      lastHelp = null;
    }

    return {
      'patientId': patientId,
      'name': profile['full_name'],
      'age': profile['age'],
      'condition': profile['condition'],
      'contactCount': (contacts as List).length,
      'lastHelp': lastHelp,
    };
  }

  void _retry() {
    setState(() {
      _profileFuture = _load();
    });
  }

  /// "today at 14:08" / "yesterday at 09:30" / "28 Nov at 17:00"
  String _when(String? iso) {
    if (iso == null) return '';
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    final time =
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'today at $time';
    if (diff == 1) return 'yesterday at $time';
    return '${d.day} ${_months[d.month - 1]} at $time';
  }

  // ---------- Edit ----------

  Future<void> _openEditor(Map<String, dynamic> data) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _EditPatientSheet(
        patientId: data['patientId'] as String,
        name: (data['name'] ?? '').toString(),
        age: data['age'] as int?,
        condition: (data['condition'] ?? '').toString(),
      ),
    );
    if (saved == true && mounted) {
      _retry();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Patient information saved')),
      );
    }
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _profileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load patient profile.'),
                  TextButton(onPressed: _retry, child: const Text('Retry')),
                ],
              ));
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: Text('No patient linked.'));
        }
        final rawName = (data['name'] ?? '').toString().trim();
        final name = rawName.isEmpty ? 'Patient' : rawName;
        final initials = name
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((part) => part.characters.first.toUpperCase())
            .join();
        final age = data['age'] as int?;
        final condition = (data['condition'] ?? '').toString().trim();
        final contactCount = data['contactCount'] as int;
        final lastHelp = data['lastHelp'] as Map<String, dynamic>?;

        return RefreshIndicator(
          onRefresh: () async => _retry(),
          child: _buildProfile(context, data, name, initials, age, condition,
              contactCount, lastHelp),
        );
      },
    );
  }

  Widget _buildProfile(
      BuildContext context,
      Map<String, dynamic> data,
      String name,
      String initials,
      int? age,
      String condition,
      int contactCount,
      Map<String, dynamic>? lastHelp,
      ) {
    final ageText = age == null ? 'Not provided' : '$age years old';
    final conditionText = condition.isEmpty ? 'Not provided' : condition;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        // Blue header
        Container(
          decoration: const BoxDecoration(
            color: AppColors.deepBlue,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                left: -60,
                top: -80,
                child: _circle(220, const Color(0x4D8FAAC3)),
              ),
              Positioned(
                right: -50,
                bottom: -70,
                child: _circle(180, const Color(0x388FAAC3)),
              ),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 44,
                        child: Row(
                          children: [
                            const SizedBox(width: 44),
                            const Expanded(
                              child: Center(
                                child: Text('Patient profile',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ),
                            Material(
                              color: const Color(0x29FFFFFF),
                              shape: const CircleBorder(),
                              child: IconButton(
                                tooltip: 'Edit patient',
                                onPressed: () => _openEditor(data),
                                icon: const Icon(Icons.edit_outlined,
                                    color: Colors.white, size: 20),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 104,
                        height: 104,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.lightBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.blue, width: 4),
                        ),
                        child: Text(initials,
                            style: const TextStyle(
                                color: AppColors.deepBlue,
                                fontSize: 34,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 12),
                      Text(name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chip(age == null ? 'Age not provided' : ageText),
                          _chip(condition.isEmpty
                              ? 'Condition not provided'
                              : condition),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            children: [
              // Details (tap to edit)
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openEditor(data),
                  child: Padding(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _infoRow(Icons.person_outline, 'Full name', name),
                        const Divider(height: 1, color: AppColors.softBlue),
                        _infoRow(Icons.cake_outlined, 'Age', ageText),
                        const Divider(height: 1, color: AppColors.softBlue),
                        _infoRow(Icons.favorite_border_rounded, 'Condition',
                            conditionText),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Last help request (replaces the old call card)
              _helpCard(lastHelp),
              const SizedBox(height: 14),

              // Familiar faces
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onOpenContacts,
                  child: Padding(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        const IconBadge(
                          icon: Icons.people_outline,
                          background: AppColors.lightGreen,
                          color: AppColors.green,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Familiar faces',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink)),
                              const SizedBox(height: 2),
                              Text(
                                contactCount == 0
                                    ? 'Add people $name knows'
                                    : '$contactCount '
                                    '${contactCount == 1 ? 'person' : 'people'} $name knows',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded,
                            color: AppColors.deepBlue),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _helpCard(Map<String, dynamic>? lastHelp) {
    Color bg;
    Color badgeBg;
    Color iconColor;
    Color titleColor;
    IconData icon;
    String title;
    String subtitle;

    if (lastHelp == null) {
      bg = Colors.white;
      badgeBg = AppColors.lightBlue;
      iconColor = AppColors.deepBlue;
      titleColor = AppColors.ink;
      icon = Icons.notifications_none_rounded;
      title = 'No help requests yet';
      subtitle = 'You will see it here when the patient asks for help';
    } else if (lastHelp['acknowledged_at'] == null) {
      bg = _lightRed;
      badgeBg = _red;
      iconColor = Colors.white;
      titleColor = _red;
      icon = Icons.notifications_active_rounded;
      title = 'Waiting for you';
      subtitle = 'Asked ${_when(lastHelp['created_at']?.toString())}';
    } else {
      bg = AppColors.lightGreen;
      badgeBg = AppColors.midGreen;
      iconColor = AppColors.green;
      titleColor = AppColors.greenText;
      icon = Icons.check_circle_outline_rounded;
      title = 'Answered';
      subtitle = 'Asked ${_when(lastHelp['created_at']?.toString())}'
          ' · answered ${_when(lastHelp['acknowledged_at']?.toString())}';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          IconBadge(icon: icon, background: badgeBg, color: iconColor),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Last help request',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted)),
                const SizedBox(height: 2),
                Text(title,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: titleColor)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style:
                    const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _circle(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  static Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0x29FFFFFF),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text,
        style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500)),
  );

  static Widget _infoRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        IconBadge(icon: icon),
        const SizedBox(width: 14),
        Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                    const TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 2),
                Text(value,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink)),
              ],
            )),
      ],
    ),
  );
}

/// Bottom sheet form to edit name, age and condition.
class _EditPatientSheet extends StatefulWidget {
  final String patientId;
  final String name;
  final int? age;
  final String condition;

  const _EditPatientSheet({
    required this.patientId,
    required this.name,
    required this.age,
    required this.condition,
  });

  @override
  State<_EditPatientSheet> createState() => _EditPatientSheetState();
}

class _EditPatientSheetState extends State<_EditPatientSheet> {
  static const _quickConditions = [
    'Dementia',
    "Alzheimer's",
    'Mild cognitive impairment',
  ];

  late final _name = TextEditingController(text: widget.name);
  late final _age =
  TextEditingController(text: widget.age == null ? '' : '${widget.age}');
  late final _condition = TextEditingController(text: widget.condition);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _condition.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final ageText = _age.text.trim();
    final condition = _condition.text.trim();

    if (name.isEmpty) {
      _snack('Please enter a name.');
      return;
    }
    int? age;
    if (ageText.isNotEmpty) {
      age = int.tryParse(ageText);
      if (age == null || age < 1 || age > 120) {
        _snack('Please enter a valid age (1–120).');
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await Supabase.instance.client.rpc('update_patient_profile', params: {
        'p_patient_id': widget.patientId,
        'p_full_name': name,
        'p_age': age,
        'p_condition': condition.isEmpty ? null : condition,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        _snack('Could not save: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
      EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Edit patient',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink)),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded,
                        color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _label('Full name'),
              _field(_name, 'e.g. John Doe'),
              const SizedBox(height: 14),
              _label('Age'),
              _field(
                _age,
                'e.g. 72',
                keyboard: TextInputType.number,
                formatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
              ),
              const SizedBox(height: 14),
              _label('Condition'),
              _field(_condition, 'e.g. Dementia'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _quickConditions.map((c) {
                  final selected = _condition.text.trim() == c;
                  return ChoiceChip(
                    label: Text(c),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) => setState(() {
                      _condition.text = c;
                    }),
                    selectedColor: AppColors.blue,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: selected ? AppColors.ink : AppColors.deepBlue,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: selected
                            ? Colors.transparent
                            : const Color(0xFFDDE5EE),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                  ),
                  icon: _saving
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                      : const Icon(Icons.check_rounded),
                  label: const Text('Save',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text,
        style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.ink)),
  );

  Widget _field(
      TextEditingController c,
      String hint, {
        TextInputType? keyboard,
        List<TextInputFormatter>? formatters,
      }) =>
      TextField(
        controller: c,
        keyboardType: keyboard,
        inputFormatters: formatters,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AppColors.muted),
          filled: true,
          fillColor: const Color(0xFFF6F8FA),
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFDDE5EE)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFDDE5EE)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.deepBlue, width: 2),
          ),
        ),
      );
}