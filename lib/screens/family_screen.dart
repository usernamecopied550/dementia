import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/colors.dart';
import '../models/contact.dart';
import '../widgets/caregiver_widgets.dart';
import 'caregiver_contacts_screen.dart' show ContactService;

/// The people the patient knows, to help him recognise them.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  final _service = ContactService();
  late Future<List<Contact>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Contact>> _load() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _service.fetchContacts(uid);
    final people = await Future.wait(rows.map((r) async => Contact.fromMap(
      r,
      photoUrl: await _service.getPhotoUrl(r['photo_path'] as String?),
    )));
    // Emergency contacts first
    people.sort((a, b) {
      if (a.isEmergency == b.isEmergency) return 0;
      return a.isEmergency ? -1 : 1;
    });
    return people;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.grey,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 14),
                  const Text(
                    'My family',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: FutureBuilder<List<Contact>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return const Center(
                        child: Text(
                          'Could not load your family.',
                          style: TextStyle(fontSize: 20, color: AppColors.muted),
                        ),
                      );
                    }

                    final people = snapshot.data ?? [];

                    if (people.isEmpty) {
                      return const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconBadge(
                              icon: Icons.people_alt_rounded,
                              size: 88,
                              background: AppColors.lightBlue,
                              color: AppColors.deepBlue,
                            ),
                            SizedBox(height: 18),
                            Text(
                              'No one added yet',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: people.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 16),
                      itemBuilder: (context, index) =>
                          _PersonCard(contact: people[index], colorIndex: index),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Big photo, name, relation, phone number and a reminder of who they are.
class _PersonCard extends StatelessWidget {
  final Contact contact;
  final int colorIndex;

  const _PersonCard({required this.contact, required this.colorIndex});

  static const _red = Color(0xFFD32F2F);

  @override
  Widget build(BuildContext context) {
    final note = contact.note;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        children: [
          // Photo + small red emergency badge
          Stack(
            clipBehavior: Clip.none,
            children: [
              ContactAvatar(contact: contact, size: 140, colorIndex: colorIndex),
              if (contact.isEmergency)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                    child: const Icon(Icons.emergency_rounded,
                        color: Colors.white, size: 18),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            contact.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              contact.relation,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.deepBlue,
              ),
            ),
          ),

          // Phone number (shown only, not tappable)
          if (contact.phone.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.lightGreen,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.phone_rounded,
                      color: AppColors.green, size: 26),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      contact.phone,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.greenText,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.softBlue,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                note,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.35,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}