import 'package:email_friend/ui/design.dart';
import 'package:flutter_test/flutter_test.dart';

/// Icon-only navigation is addressed by its accessible name.
Finder navigationTab(String label) => find.descendant(
  of: find.byType(PastelNavigation),
  matching: find.bySemanticsLabel(label),
);
