import 'dart:math' as math;
import 'dart:ui';

/// Geometry of a classic 15x15 Ludo board, shared by the painter and hit
/// testing. Coordinates are in board cells (0..14) with y growing downwards.
class BoardGeometry {
  const BoardGeometry._();

  static const double cells = 15;

  /// The 52 ring cells in travel order.
  static const List<Offset> ringPath = <Offset>[
    Offset(6, 13), Offset(6, 12), Offset(6, 11), Offset(6, 10), Offset(6, 9),
    Offset(5, 8), Offset(4, 8), Offset(3, 8), Offset(2, 8), Offset(1, 8),
    Offset(0, 8), Offset(0, 7), Offset(0, 6),
    Offset(1, 6), Offset(2, 6), Offset(3, 6), Offset(4, 6), Offset(5, 6),
    Offset(6, 5), Offset(6, 4), Offset(6, 3), Offset(6, 2), Offset(6, 1),
    Offset(6, 0), Offset(7, 0),
    Offset(8, 0), Offset(8, 1), Offset(8, 2), Offset(8, 3), Offset(8, 4),
    Offset(8, 5),
    Offset(9, 6), Offset(10, 6), Offset(11, 6), Offset(12, 6), Offset(13, 6),
    Offset(14, 6), Offset(14, 7), Offset(14, 8),
    Offset(13, 8), Offset(12, 8), Offset(11, 8), Offset(10, 8), Offset(9, 8),
    Offset(8, 9), Offset(8, 10), Offset(8, 11), Offset(8, 12), Offset(8, 13),
    Offset(8, 14), Offset(7, 14), Offset(6, 14),
  ];

  /// Home column cells for seat 0..3, ordered from ring entry to centre.
  static const List<List<Offset>> homeColumns = <List<Offset>>[
    <Offset>[Offset(1, 7), Offset(2, 7), Offset(3, 7), Offset(4, 7), Offset(5, 7)],
    <Offset>[Offset(7, 1), Offset(7, 2), Offset(7, 3), Offset(7, 4), Offset(7, 5)],
    <Offset>[Offset(13, 7), Offset(12, 7), Offset(11, 7), Offset(10, 7), Offset(9, 7)],
    <Offset>[Offset(7, 13), Offset(7, 12), Offset(7, 11), Offset(7, 10), Offset(7, 9)],
  ];

  /// Base (yard) rectangles in cells.
  static const List<Rect> bases = <Rect>[
    Rect.fromLTWH(0, 0, 6, 6), // red, top-left
    Rect.fromLTWH(9, 0, 6, 6), // green, top-right
    Rect.fromLTWH(9, 9, 6, 6), // yellow, bottom-right
    Rect.fromLTWH(0, 9, 6, 6), // blue, bottom-left
  ];

  /// The 2x2 token slots inside every base.
  static const List<List<Offset>> baseSlots = <List<Offset>>[
    <Offset>[Offset(1.5, 1.5), Offset(4.5, 1.5), Offset(1.5, 4.5), Offset(4.5, 4.5)],
    <Offset>[Offset(10.5, 1.5), Offset(13.5, 1.5), Offset(10.5, 4.5), Offset(13.5, 4.5)],
    <Offset>[Offset(10.5, 10.5), Offset(13.5, 10.5), Offset(10.5, 13.5), Offset(13.5, 13.5)],
    <Offset>[Offset(1.5, 10.5), Offset(4.5, 10.5), Offset(1.5, 13.5), Offset(4.5, 13.5)],
  ];

  static const int kHomeStepValue = 56;
  static const int kFirstHomeStepValue = 51;
  static const List<int> kSeatStartValue = <int>[13, 26, 39, 0];

  static Offset cellCentre(Offset cell) => Offset(cell.dx + 0.5, cell.dy + 0.5);

  /// Finished token slots inside each seat's own colored center triangle:
  /// seat 0 = Left (Red), seat 1 = Top (Green), seat 2 = Right (Yellow), seat 3 = Bottom (Blue).
  static const List<List<Offset>> finishedSlots = <List<Offset>>[
    <Offset>[Offset(6.35, 6.85), Offset(6.35, 8.15), Offset(6.72, 7.25), Offset(6.72, 7.75)],
    <Offset>[Offset(6.85, 6.35), Offset(8.15, 6.35), Offset(7.25, 6.72), Offset(7.75, 6.72)],
    <Offset>[Offset(8.65, 6.85), Offset(8.65, 8.15), Offset(8.28, 7.25), Offset(8.28, 7.75)],
    <Offset>[Offset(6.85, 8.65), Offset(8.15, 8.65), Offset(7.25, 8.28), Offset(7.75, 8.28)],
  ];

  /// Exact board position of a token. [pos] follows the engine model.
  static Offset tokenCell(int seat, int tokenIndex, int pos) {
    if (pos < 0) {
      final List<Offset> slots = baseSlots[seat];
      return slots[tokenIndex % slots.length];
    }
    if (pos >= kHomeStepValue) {
      final List<Offset> slots = finishedSlots[seat % finishedSlots.length];
      return slots[tokenIndex % slots.length];
    }
    if (pos >= kFirstHomeStepValue) {
      return cellCentre(homeColumns[seat][pos - kFirstHomeStepValue]);
    }
    final int ring = (kSeatStartValue[seat] + pos) % 52;
    return cellCentre(ringPath[ring]);
  }

  /// Slight fan-out when several tokens share a cell.
  static Offset overlapNudge(int index, int total) {
    if (total <= 1) return Offset.zero;
    const double radius = 0.22;
    final double angle = (2 * math.pi * index) / total;
    return Offset(radius * math.cos(angle), radius * math.sin(angle));
  }
}
