import 'package:material_ui/material_ui.dart';

import 'images.dart';
import 'reminders.dart';
import 'storage.dart';
import 'store.dart';
import 'ui/cart_page.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

final _navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await Storage.open();

  late final AppStore store;
  final reminders = Reminders(
    onOpenCart: (id) {
      if (store.cart(id) == null) return;
      _navigator.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => CartPage(store: store, cartId: id),
        ),
      );
    },
  );
  store = AppStore(
    persist: storage.write,
    syncReminders: reminders.sync,
    images: BoardImages(read: storage.readImage, write: storage.writeImage),
  );

  var damaged = false;
  try {
    store.load(await storage.read());
    await storage.removeUnusedImages(store.imageFiles);
  } on FormatException {
    damaged = true;
    await storage.setAside();
  }

  runApp(
    KeepMeApp(
      store: store,
      permissions: (
        requestNotifications: reminders.requestPermission,
        canBeExact: reminders.canBeExact,
        requestExact: reminders.requestExact,
      ),
      dataWasDamaged: damaged,
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) => reminders.handleLaunch());
}

class KeepMeApp extends StatelessWidget {
  const KeepMeApp({
    super.key,
    required this.store,
    required this.permissions,
    this.dataWasDamaged = false,
  });

  final AppStore store;
  final ReminderPermissions permissions;
  final bool dataWasDamaged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => MaterialApp(
      title: 'KeepMe',
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: store.themeMode,
      home: HomePage(
        store: store,
        permissions: permissions,
        dataWasDamaged: dataWasDamaged,
      ),
    ),
  );
}
