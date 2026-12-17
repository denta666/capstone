import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../features/account/account_screen.dart';
import '../features/account/auth_controller.dart';
import '../features/account/login_gate.dart';
import '../features/chatbot/chatbot_screen.dart';
import '../features/home/home_screen.dart';
import '../features/marketplace/marketplace_screen.dart';
import '../features/production/production_screen.dart';
import 'app_navigation.dart';

/// Nomor tab logis untuk Produksi. Hanya penjual yang melihat tab ini.
const _productionTab = 2;

class _Tab {
  const _Tab(this.logicalIndex, this.destination);

  final int logicalIndex;
  final NavigationDestination destination;
}

const _beranda = _Tab(
  0,
  NavigationDestination(
    icon: Icon(Icons.home_outlined),
    selectedIcon: Icon(Icons.home_rounded),
    label: 'Beranda',
  ),
);
const _marketplace = _Tab(
  1,
  NavigationDestination(
    icon: Icon(Icons.storefront_outlined),
    selectedIcon: Icon(Icons.storefront_rounded),
    label: 'Marketplace',
  ),
);
const _produksi = _Tab(
  _productionTab,
  NavigationDestination(
    icon: Icon(Icons.spa_outlined),
    selectedIcon: Icon(Icons.spa_rounded),
    label: 'Produksi',
  ),
);
const _ecobot = _Tab(
  3,
  NavigationDestination(
    icon: Icon(Icons.smart_toy_outlined),
    selectedIcon: Icon(Icons.smart_toy_rounded),
    label: 'EcoBot',
  ),
);
const _akun = _Tab(
  4,
  NavigationDestination(
    icon: Icon(Icons.person_outline),
    selectedIcon: Icon(Icons.person_rounded),
    label: 'Akun',
  ),
);

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context) {
    // Daftar tab mengikuti peran: login/logout atau disetujui jadi mitra langsung berlaku.
    return ListenableBuilder(
      listenable: AuthController.instance,
      builder: (context, _) {
        final isSeller = AuthController.instance.isSeller;
        final tabs = <_Tab>[
          _beranda,
          _marketplace,
          if (isSeller) _produksi,
          _ecobot,
          _akun,
        ];

        return ValueListenableBuilder<int>(
          valueListenable: mainTabIndex,
          builder: (context, logical, _) {
            // Pembeli/tamu tidak punya tab Produksi: kembalikan ke Beranda.
            if (logical == _productionTab && !isSeller) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mainTabIndex.value == _productionTab) mainTabIndex.value = 0;
              });
              logical = 0;
            }
            final selected = tabs.indexWhere((t) => t.logicalIndex == logical);

            return Scaffold(
              body: IndexedStack(
                index: logical,
                children: [
                  const HomeScreen(),
                  const MarketplaceScreen(),
                  // Untuk non-penjual halaman ini tidak dibuat sama sekali.
                  if (isSeller) const ProductionScreen() else const SizedBox.shrink(),
                  const LoginGate(
                    title: 'EcoBot',
                    icon: Icons.smart_toy_rounded,
                    message:
                        'EcoBot adalah asisten pintar untuk kompos. Fitur ini hanya untuk pengguna yang sudah masuk. Daftar dan masuk dulu, ya.',
                    child: ChatbotScreen(),
                  ),
                  const AccountScreen(),
                ],
              ),
              bottomNavigationBar: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: NavigationBar(
                  selectedIndex: selected < 0 ? 0 : selected,
                  onDestinationSelected: (i) =>
                      mainTabIndex.value = tabs[i].logicalIndex,
                  destinations: [for (final t in tabs) t.destination],
                ),
              ),
            );
          },
        );
      },
    );
  }
}