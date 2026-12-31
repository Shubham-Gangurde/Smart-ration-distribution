import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(); // Configure with FlutterFire before running.
  runApp(const SmartRationApp());
}

class SmartRationApp extends StatelessWidget {
  const SmartRationApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Smart Ration',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true),
    home: const AuthGate(),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, auth) {
      if (auth.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (auth.data == null) return const PhoneLoginPage();
      return RoleGate(uid: auth.data!.uid);
    },
  );
}

class PhoneLoginPage extends StatefulWidget {
  const PhoneLoginPage({super.key});
  @override
  State<PhoneLoginPage> createState() => _PhoneLoginPageState();
}
class _PhoneLoginPageState extends State<PhoneLoginPage> {
  final phone = TextEditingController(text: '+91');
  final otp = TextEditingController();
  String? verificationId;
  bool busy = false;
  String message = '';
  Future<void> sendOtp() async {
    setState(() { busy = true; message = ''; });
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone.text.trim(),
      verificationCompleted: (credential) async {
        await FirebaseAuth.instance.signInWithCredential(credential);
      },
      verificationFailed: (e) => setState(() { busy = false; message = e.message ?? 'OTP send failed'; }),
      codeSent: (id, _) => setState(() { verificationId = id; busy = false; message = 'OTP sent. Enter the code.'; }),
      codeAutoRetrievalTimeout: (id) => verificationId = id,
    );
  }
  Future<void> verifyOtp() async {
    if (verificationId == null) return;
    setState(() => busy = true);
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId!, smsCode: otp.text.trim());
      await FirebaseAuth.instance.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      setState(() { busy = false; message = e.message ?? 'Invalid OTP'; });
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Smart Ration Login')),
    body: Padding(padding: const EdgeInsets.all(20), child: Column(
      mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.account_balance, size: 64, color: Colors.green),
        const SizedBox(height: 16),
        TextField(controller: phone, keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Registered mobile number', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        if (verificationId != null) TextField(controller: otp, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'SMS OTP', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        FilledButton(onPressed: busy ? null : (verificationId == null ? sendOtp : verifyOtp),
          child: Text(busy ? 'Please wait…' : (verificationId == null ? 'Send OTP' : 'Verify OTP'))),
        if (message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(message)),
      ],
    )),
  );
}

class RoleGate extends StatelessWidget {
  final String uid;
  const RoleGate({super.key, required this.uid});
  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
    stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
    builder: (context, snap) {
      if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (!snap.data!.exists) return Scaffold(
        appBar: AppBar(title: const Text('Account setup')),
        body: const Center(child: Padding(padding: EdgeInsets.all(24),
          child: Text('Your mobile number is verified, but an admin must create/link your consumer or shopkeeper profile in the users collection.'))),
      );
      final role = snap.data!.data()?['role'];
      if (role == 'admin') return const AdminHomePage();
      return ConsumerHomePage(uid: uid, user: snap.data!.data()!);
    },
  );
}

class ConsumerHomePage extends StatelessWidget {
  final String uid;
  final Map<String,dynamic> user;
  const ConsumerHomePage({super.key, required this.uid, required this.user});
  @override
  Widget build(BuildContext context) {
    final ration = Map<String,dynamic>.from(user['quota'] ?? {});
    return Scaffold(
      appBar: AppBar(title: const Text('Consumer Dashboard'), actions: [
        IconButton(onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout))
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(user['name'] ?? 'Consumer'), subtitle: Text('Family members: ${user['familyMembers'] ?? 0}'))),
        const Text('Monthly ration entitlement', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        Row(children: [
          Expanded(child: QuotaCard(title: 'Wheat', kg: ration['wheat'] ?? 0, icon: Icons.grain)),
          Expanded(child: QuotaCard(title: 'Rice', kg: ration['rice'] ?? 0, icon: Icons.rice_bowl)),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => FamilyRequestPage(uid: uid))),
          icon: const Icon(Icons.family_restroom), label: const Text('Request family details update')),
        const SizedBox(height: 20),
        const Text('Recent transactions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
          stream: FirebaseFirestore.instance.collection('transactions')
            .where('consumerUid', isEqualTo: uid).orderBy('createdAt', descending: true).limit(20).snapshots(),
          builder: (context, s) {
            if (s.hasError) return const Text('Could not load transactions. Check Firestore index/rules.');
            if (!s.hasData) return const LinearProgressIndicator();
            if (s.data!.docs.isEmpty) return const Text('No transactions yet.');
            return Column(children: s.data!.docs.map((d) {
              final t = d.data();
              final date = (t['createdAt'] as Timestamp?)?.toDate();
              return Card(child: ListTile(
                title: Text('${t['grain'] ?? 'Ration'} — ${t['quantityKg'] ?? 0} kg'),
                subtitle: Text(date == null ? 'Date unavailable' : DateFormat('dd MMM yyyy, hh:mm a').format(date)),
                trailing: Text(t['status'] ?? 'Recorded'),
              ));
            }).toList());
          },
        ),
        const SizedBox(height: 20),
        const Text('Available shop stock', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const StockView(),
      ]),
    );
  }
}
class QuotaCard extends StatelessWidget {
  final String title; final dynamic kg; final IconData icon;
  const QuotaCard({super.key, required this.title, required this.kg, required this.icon});
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(14),
    child: Column(children: [Icon(icon, size: 30), Text(title), Text('$kg kg',
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))])));
}
class StockView extends StatelessWidget {
  const StockView({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
    stream: FirebaseFirestore.instance.collection('inventory').doc('shop1').snapshots(),
    builder: (context, s) {
      if (!s.hasData || !s.data!.exists) return const ListTile(title: Text('Stock data not available'));
      final d = s.data!.data()!;
      return Card(child: Column(children: [
        ListTile(title: const Text('Wheat stock'), trailing: Text('${d['wheatKg'] ?? 0} kg')),
        ListTile(title: const Text('Rice stock'), trailing: Text('${d['riceKg'] ?? 0} kg')),
      ]));
    },
  );
}

class FamilyRequestPage extends StatefulWidget {
  final String uid;
  const FamilyRequestPage({super.key, required this.uid});
  @override
  State<FamilyRequestPage> createState() => _FamilyRequestPageState();
}
class _FamilyRequestPageState extends State<FamilyRequestPage> {
  final details = TextEditingController();
  String requestType = 'Add member';
  bool saving = false;
  Future<void> submit() async {
    if (details.text.trim().isEmpty) return;
    setState(() => saving = true);
    await FirebaseFirestore.instance.collection('familyRequests').add({
      'consumerUid': widget.uid, 'type': requestType, 'details': details.text.trim(),
      'status': 'pending', 'createdAt': FieldValue.serverTimestamp(),
    });
    if (mounted) { setState(() => saving = false); Navigator.pop(context); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Family update request')),
    body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
      DropdownButtonFormField(value: requestType, items: const [
        DropdownMenuItem(value: 'Add member', child: Text('Add member')),
        DropdownMenuItem(value: 'Remove member', child: Text('Remove member')),
      ], onChanged: (v) => setState(() => requestType = v!)),
      const SizedBox(height: 12),
      TextField(controller: details, maxLines: 4,
        decoration: const InputDecoration(labelText: 'Details (official verification required)', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      FilledButton(onPressed: saving ? null : submit, child: const Text('Submit request')),
    ])),
  );
}

class AdminHomePage extends StatelessWidget {
  const AdminHomePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Shopkeeper Dashboard'), actions: [
      IconButton(onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout))
    ]),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Live inventory', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const StockView(),
      const SizedBox(height: 16),
      const Text('Recent transactions', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
        stream: FirebaseFirestore.instance.collection('transactions')
          .orderBy('createdAt', descending: true).limit(30).snapshots(),
        builder: (context, s) {
          if (!s.hasData) return const LinearProgressIndicator();
          return Column(children: s.data!.docs.map((d) {
            final t = d.data();
            final mismatch = (t['mismatchFlag'] ?? false) == true;
            return Card(child: ListTile(
              leading: Icon(mismatch ? Icons.warning_amber : Icons.check_circle,
                color: mismatch ? Colors.orange : Colors.green),
              title: Text('${t['grain'] ?? 'Ration'} — ${t['quantityKg'] ?? 0} kg'),
              subtitle: Text('Consumer: ${t['consumerUid'] ?? 'Unknown'}'),
              trailing: Text(mismatch ? 'Review' : (t['status'] ?? 'OK')),
            ));
          }).toList());
        },
      ),
      const SizedBox(height: 16),
      const Text('Pending family requests', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
        stream: FirebaseFirestore.instance.collection('familyRequests')
          .where('status', isEqualTo: 'pending').snapshots(),
        builder: (context, s) {
          if (!s.hasData) return const LinearProgressIndicator();
          return Column(children: s.data!.docs.map((d) => Card(child: ListTile(
            title: Text(d.data()['type'] ?? 'Request'),
            subtitle: Text(d.data()['details'] ?? ''),
          ))).toList());
        },
      ),
    ]),
  );
}
