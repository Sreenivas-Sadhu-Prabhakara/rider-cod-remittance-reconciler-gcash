import 'package:flutter/material.dart';

import 'common.dart';
import 'rider_screen.dart';
import 'scope.dart';
import 'shop_screen.dart';

/// Two roles on one app: the rider's bag and the shop's dashboard. A rider's
/// phone lives on the first tab, the shop's on the second; a one-person shop
/// uses both.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final warning =
        store.loadError ??
        store.saveError ??
        (store.isPersistent
            ? null
            : 'This phone gave the app no storage: nothing will be kept.');
    return Scaffold(
      body: Column(
        children: [
          if (warning != null)
            SafeArea(bottom: false, child: WarningBanner(warning)),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: const [RiderScreen(), ShopScreen()],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.two_wheeler), label: 'Rider'),
          NavigationDestination(icon: Icon(Icons.storefront), label: 'Shop'),
        ],
      ),
    );
  }
}
