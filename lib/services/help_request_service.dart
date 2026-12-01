import 'package:supabase_flutter/supabase_flutter.dart';

class HelpRequestService {
  final supabase = Supabase.instance.client;

  // Patient sends a help request
  Future<void> sendHelpRequest() async {
    final userId = supabase.auth.currentUser!.id;

    final relationship = await supabase
        .from('caregiver_patients')
        .select('caregiver_id')
        .eq('patient_id', userId)
        .maybeSingle();

    if (relationship == null) {
      throw Exception('No caregiver linked');
    }

    try {
      await supabase.from('help_requests').insert({
        'patient_id': userId,
        'caregiver_id': relationship['caregiver_id'],
      });
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw Exception('HELP_REQUEST_PENDING');
      }
      rethrow;
    }
  }

  // Caregiver retrieves pending help requests
  Future<List<Map<String, dynamic>>> getPendingRequests() async {
    final userId = supabase.auth.currentUser!.id;

    final requests = await supabase
        .from('help_requests')
        .select()
        .eq('caregiver_id', userId)
        .isFilter('acknowledged_at', null)
        .order('created_at', ascending: false);

    return requests;
  }

  // Caregiver acknowledges a help request
  Future<void> acknowledgeRequest(int requestId) async {
    final userId = supabase.auth.currentUser!.id;

    await supabase
        .from('help_requests')
        .update({
      'acknowledged_at': DateTime.now().toUtc().toIso8601String(),
    })
        .eq('id', requestId)
        .eq('caregiver_id', userId)
        .isFilter('acknowledged_at', null);
  }
  Stream<List<Map<String, dynamic>>> watchPendingRequests() {
    final userId = supabase.auth.currentUser!.id;

    return supabase
        .from('help_requests')
        .stream(primaryKey: ['id'])
        .eq('caregiver_id', userId)
        .map((rows) {
      final pending = rows
          .where((row) => row['acknowledged_at'] == null)
          .toList();

      pending.sort((a, b) => b['created_at']
          .toString()
          .compareTo(a['created_at'].toString()));

      return pending;
    });
  }
  // Patient watches their own help requests
  Stream<List<Map<String, dynamic>>> watchPatientRequests() {
    final userId = supabase.auth.currentUser!.id;

    return supabase
        .from('help_requests')
        .stream(primaryKey: ['id'])
        .eq('patient_id', userId)
        .order('created_at', ascending: false);
  }
}