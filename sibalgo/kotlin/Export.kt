@file:OptIn(kotlin.experimental.ExperimentalNativeApi::class)

import kotlin.native.CName
import tk.glucodata.drivers.sibionics.StockAlgorithm

private var algorithm = StockAlgorithm(1.58f)

@CName("sib_reset")
fun sibReset(sensitivity: Float) {
    algorithm = StockAlgorithm(sensitivity)
}

@CName("sib_process")
fun sibProcess(rawMmol: Double, temperatureC: Double, index: Int, live: Int): Double =
    algorithm.process(rawMmol.toFloat(), temperatureC.toFloat(), index, live != 0).toDouble()
