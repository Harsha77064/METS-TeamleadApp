import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'auth.dart';
import 'field_work.dart';
import 'field_work_data.dart';
import 'models.dart';
import 'overview.dart';
import 'performance.dart';
import 'reviews.dart';
import 'ui.dart';

void main() => runApp(const FieldForceApp());

class FieldForceApp extends StatefulWidget {
  const FieldForceApp({super.key});

  @override
  State<FieldForceApp> createState() => _FieldForceAppState();
}

class _FieldForceAppState extends State<FieldForceApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _api = Api();
  late final _start = _api.restore();

  @override
  void initState() {
    super.initState();
    _api.onSignedOut = () {
      final navigator = _navigator.currentState;
      if (navigator == null) return;
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => _login(notice: 'Your session ended. Sign in again.'),
        ),
        (_) => false,
      );
    };
  }

  Widget _shell() => TeamLeadShell(api: _api, login: _login);

  LoginPage _login({String? notice}) =>
      LoginPage(api: _api, app: _shell, notice: notice);

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FieldForce · Team Lead',
    navigatorKey: _navigator,
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    builder: (context, child) => ColoredBox(
      color: const Color(0xFF0C0E14),
      child: Center(
        child: ClipRect(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 490),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    ),
    home: FutureBuilder<bool>(
      future: _start,
      builder: (context, snapshot) => switch (snapshot.data) {
        null => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        true => _shell(),
        false => _login(),
      },
    ),
  );
}

enum _Tab { home, reviews, team, performance, profile }

class TeamLeadShell extends StatefulWidget {
  const TeamLeadShell({super.key, required this.api, required this.login});
  final Api api;
  final Widget Function() login;

  @override
  State<TeamLeadShell> createState() => _TeamLeadShellState();
}

class _TeamLeadShellState extends State<TeamLeadShell>
    with WidgetsBindingObserver {
  late final _data = FieldForceData(widget.api)..load();
  late final _fieldWork = FieldWorkData(widget.api);
  _Tab _tab = _Tab.home;
  bool _monthly = false;
  VisitStatus _reviewStatus = VisitStatus.pending;
  Employee? _reviewEmployee;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _fieldWork.setForeground(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fieldWork.setForeground(true);
      unawaited(_data.load());
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _fieldWork.setForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fieldWork.dispose();
    _data.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    _fieldWork.setForeground(false);
    await widget.api.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => widget.login()),
      (_) => false,
    );
  }

  void _selectTab(_Tab tab) => setState(() {
    _tab = tab;
    _monthly = false;
    _reviewEmployee = null;
    _reviewStatus = VisitStatus.pending;
  });

  void _reviews({Employee? employee}) => setState(() {
    _tab = _Tab.reviews;
    _reviewEmployee = employee;
    _reviewStatus = VisitStatus.pending;
  });

  void _openMonthly() => setState(() {
    _tab = _Tab.performance;
    _monthly = true;
  });

  Future<void> _openEmployee(Employee employee) async {
    final showReviews = await openPage<bool>(
      context,
      EmployeePage(data: _data, employee: employee),
    );
    if (mounted && showReviews == true) _reviews(employee: employee);
  }

  Future<void> _map() async {
    final employee = await openPage<Employee>(
      context,
      TeamMapPage(data: _data),
    );
    if (mounted && employee != null) _reviews(employee: employee);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _data,
    builder: (context, _) {
      final data = _data;
      if (data.profile == null) {
        return Scaffold(
          body: Center(
            child: data.error == null
                ? const CircularProgressIndicator()
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Caption(data.error!, color: salmon, bold: true),
                        const SizedBox(height: 12),
                        primary('Try again', data.load),
                        TextButton(
                          onPressed: _logout,
                          child: const Text('Sign out'),
                        ),
                      ],
                    ),
                  ),
          ),
        );
      }
      final Widget page = switch (_tab) {
        _Tab.home => HomePage(
          data: data,
          onReviews: () => _reviews(),
          onMap: _map,
          onTargets: () => _selectTab(_Tab.performance),
          onPayroll: _openMonthly,
          fieldWork: _fieldWork,
        ),
        _Tab.reviews => ReviewList(
          data: data,
          status: _reviewStatus,
          employee: _reviewEmployee,
          onStatus: (status) => setState(() => _reviewStatus = status),
          onClearEmployee: () => setState(() => _reviewEmployee = null),
        ),
        _Tab.team => TeamPage(
          data: data,
          onMap: _map,
          onEmployee: _openEmployee,
        ),
        _Tab.performance =>
          _monthly
              ? MonthlyPage(
                  data: data,
                  onBack: () => setState(() => _monthly = false),
                )
              : TargetsPage(data: data, onMonthly: _openMonthly),
        _Tab.profile => ProfilePage(
          data: data,
          onTeam: () => _selectTab(_Tab.team),
          onMonthly: _openMonthly,
          onAttendance: () => openPage<void>(
            context,
            LeadAttendanceReport(data: _fieldWork, profile: data.me),
          ),
          onEmployeeAttendance: () =>
              openPage<void>(context, EmployeeAttendanceDirectory(data: data)),
          onLogout: _logout,
        ),
      };
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (data.error case final error?)
                Material(
                  color: const Color(0xFF48281E),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.cloud_off, color: salmon),
                    title: Text(error, style: const TextStyle(fontSize: 12)),
                    trailing: TextButton(
                      onPressed: data.load,
                      child: const Text('Retry'),
                    ),
                  ),
                ),
              if (data.loading) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: RefreshIndicator(onRefresh: data.load, child: page),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          height: 62,
          selectedIndex: _tab.index,
          backgroundColor: surface,
          indicatorColor: const Color(0xFF263252),
          onDestinationSelected: (index) => _selectTab(_Tab.values[index]),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: lightBlue),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.fact_check_outlined),
              selectedIcon: Icon(Icons.fact_check, color: lightBlue),
              label: 'Reviews',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups, color: lightBlue),
              label: 'Team',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart, color: lightBlue),
              label: 'Performance',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person, color: lightBlue),
              label: 'Profile',
            ),
          ],
        ),
      );
    },
  );
}
