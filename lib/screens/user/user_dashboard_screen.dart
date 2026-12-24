
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:bahisaathi/screens/admin/widgets/floating_calculator_overlay.dart';
import 'package:bahisaathi/services/customer_voice_service.dart';
import '../../services/app_update_service.dart';
import '../admin/widgets/customer_voice_sheet.dart';

import 'user_loan_list_screen.dart';
import 'user_calculator_screen.dart';
import 'user_profile_screen.dart';
import 'customer_reports_screen.dart';

class UserDashboardScreen extends StatefulWidget {
final String customerUid;
final String customerEmail;
final String adminUid;

const UserDashboardScreen({
super.key,
required this.customerUid,
required this.customerEmail,
required this.adminUid,
});

@override
State<UserDashboardScreen> createState() => _UserDashboardScreenState();
}

class _UserDashboardScreenState extends State<UserDashboardScreen> {
final BahiSaathiVoiceClient _voiceClient = BahiSaathiVoiceClient(
workerUrl: Uri.parse(
'https://bahisaathi-voice.bahisaathi-akcodex12.workers.dev',
),
);

@override
void initState() {
super.initState();
WidgetsBinding.instance.addPostFrameCallback((_) {
AppUpdateService.checkForUpdate(context);
});
}

@override
void dispose() {
_voiceClient.dispose();
super.dispose();
}

Future _buildReadOnlyLoanSummary() async {
  try {
final snap = await FirebaseFirestore.instance
    .collection('admins')
    .doc(widget.adminUid)
    .collection('customers')
    .doc(widget.customerUid)
    .collection('loans')
    .get();

double totalPrincipal = 0;
double totalOutstanding = 0;
double totalInterest = 0;

final loans = snap.docs.map((doc) {
final d = doc.data();
final principal =
((d['principal'] ?? d['amount'] ?? 0) as num).toDouble();
final outstanding =
((d['outstanding'] ?? d['balance'] ?? principal) as num).toDouble();
final interest =
((d['interestAccrued'] ?? d['interest'] ?? 0) as num).toDouble();

totalPrincipal += principal;
totalOutstanding += outstanding;
totalInterest += interest;

return {
'id': doc.id,
'principal': principal,
'outstanding': outstanding,
'interestAccrued': interest,
'status': (d['status'] ?? 'active').toString(),
};
}).toList();

return {
'customerUid': widget.customerUid,
'activeLoanCount': loans.length,
'totalPrincipal': totalPrincipal,
'totalOutstanding': totalOutstanding,
'totalInterestAccrued': totalInterest,
'loans': loans,
};
} catch (_) {
return {
'customerUid': widget.customerUid,
'activeLoanCount': 0,
'totalPrincipal': 0,
'totalOutstanding': 0,
'totalInterestAccrued': 0,
'loans': const [],
};
}
}

Future<void> _openVoiceSheet() async {
final summary = await _buildReadOnlyLoanSummary();
if (!mounted) return;

await showModalBottomSheet(
context: context,
isScrollControlled: true,
builder: (_) => CustomerVoiceSheet(
userRole: 'customer',
readOnlyLoanSummary: summary,
voiceClient: _voiceClient,
),
);
}

@override
Widget build(BuildContext context) {
return Scaffold(
appBar: AppBar(
title: const Text(
'My Dashboard',
style: TextStyle(fontWeight: FontWeight.bold),
),
centerTitle: true,
backgroundColor: Colors.green,
foregroundColor: Colors.white,
),
floatingActionButton: FloatingActionButton.extended(
backgroundColor: const Color(0xFF128C7E),
foregroundColor: Colors.white,
onPressed: _openVoiceSheet,
icon: const Icon(Icons.mic),
label: const Text('Voice'),
),
body: FloatingCalculatorOverlay(
child: SingleChildScrollView(
padding: const EdgeInsets.all(20),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text(
'Welcome',
style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
),
const SizedBox(height: 8),
Text(
widget.customerEmail,
style: const TextStyle(color: Colors.grey),
),
const SizedBox(height: 25),
_dashboardCard(
icon: Icons.account_balance_wallet_outlined,
title: 'My Loans',
subtitle: 'View your loans',
onTap: () => Navigator.push(
context,
MaterialPageRoute(
builder: (_) => UserLoanListScreen(
customerUid: widget.customerUid,
customerEmail: widget.customerEmail,
adminUid: widget.adminUid,
),
),
),
),
_dashboardCard(
icon: Icons.calculate_outlined,
title: 'Calculator',
subtitle: 'Calculate your loans',
onTap: () => Navigator.push(
context,
MaterialPageRoute(builder: (_) => const CalculatorTab()),
),
),
_dashboardCard(
icon: Icons.bar_chart_outlined,
title: 'My Reports',
subtitle: 'View your reports',
onTap: () => Navigator.push(
context,
MaterialPageRoute(
builder: (_) => CustomerReportsScreen(
customerUid: widget.customerUid,
customerEmail: widget.customerEmail,
adminUid: widget.adminUid,
),
),
),
),
_dashboardCard(
icon: Icons.person_outline,
title: 'My Profile',
subtitle: 'View your profile',
onTap: () => Navigator.push(
context,
MaterialPageRoute(
builder: (_) => UserProfileScreen(
customerEmail: widget.customerEmail,
adminUid: widget.adminUid,
),
),
),
),
const SizedBox(height: 20),
SizedBox(
width: double.infinity,
height: 50,
child: OutlinedButton.icon(
onPressed: () async {
await FirebaseAuth.instance.signOut();
if (!context.mounted) return;
Navigator.pop(context);
},
icon: const Icon(Icons.logout),
label: const Text('Logout'),
),
),
],
),
),
),
);
}

Widget _dashboardCard({
required IconData icon,
required String title,
required String subtitle,
VoidCallback? onTap,
}) {
return Card(
margin: const EdgeInsets.only(bottom: 12),
child: ListTile(
leading: CircleAvatar(
backgroundColor: Colors.green.shade50,
child: Icon(icon, color: Colors.green),
),
title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
subtitle: Text(subtitle),
trailing: const Icon(Icons.arrow_forward_ios, size: 16),
onTap: onTap,
),
);
}
}

