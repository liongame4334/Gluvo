import 'dart:ffi';

typedef _ResetC = Void Function(Float);
typedef _Reset = void Function(double);
typedef _ProcessC = Double Function(Double, Double, Int32, Int32);
typedef _Process = double Function(double, double, int, int);

/// Kotlin/Native ile derlenen algoritmaya köprü.
class SibAlgo {
  final _Reset reset;
  final _Process _process;
  SibAlgo._(this.reset, this._process);

  static SibAlgo? open() {
    try {
      final lib = DynamicLibrary.open('SibAlgo.framework/SibAlgo');
      return SibAlgo._(
        lib.lookupFunction<_ResetC, _Reset>('sib_reset'),
        lib.lookupFunction<_ProcessC, _Process>('sib_process'),
      );
    } catch (_) {
      return null;
    }
  }

  /// Kayıtlar sıra numarasına göre artan verilmelidir. mmol/L döner.
  double process(double rawMmol, double tempC, int index, bool live) =>
      _process(rawMmol, tempC, index, live ? 1 : 0);
}
