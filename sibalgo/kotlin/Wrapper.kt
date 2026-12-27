// JugglucoNG (GPL-3) SibionicsAlgorithmContext.processStock mantigi (V116A).
package tk.glucodata.drivers.sibionics

import kotlin.math.abs
import kotlin.math.max
import tk.glucodata.drivers.sibionics.v116a.SibionicsExactV116ACore

internal class StockAlgorithm(sensitivity: Float) {
    private val core = SibionicsExactV116ACore(sensitivity)
    private var liveDelta = Float.NaN
    private var replayDelta = Float.NaN

    fun process(rawMmol: Float, temperatureC: Float, index: Int, live: Boolean): Float {
        if (!rawMmol.isFinite() || rawMmol <= 0f) return Float.NaN
        val candidate = core.process(rawMmol, temperatureC, index)
        val display = if (live) liveValue(rawMmol, candidate) else replayValue(rawMmol, candidate)
        if (!display.isFinite() || display > 50f) {
            if (live) liveDelta = Float.NaN else replayDelta = Float.NaN
            return round(rawMmol)
        }
        return max(display, 0f)
    }

    private fun usable(v: Float?) = v != null && v.isFinite() && v > 1f && v <= 50f
    private fun usableDelta(d: Float) = d.isFinite() && abs(d) < 40f

    private fun liveValue(raw: Float, candidate: Float?): Float {
        if (candidate != null && usable(candidate)) {
            liveDelta = candidate - raw
            return candidate
        }
        val delta = when {
            usableDelta(liveDelta) -> liveDelta
            usableDelta(replayDelta) -> replayDelta
            else -> Float.NaN
        }
        if (!delta.isFinite()) return round(raw)
        liveDelta = delta
        return round(raw + delta)
    }

    private fun replayValue(raw: Float, candidate: Float?): Float {
        if (candidate != null && usable(candidate)) {
            val delta = candidate - raw
            replayDelta = delta
            liveDelta = delta
            return candidate
        }
        return if (usableDelta(replayDelta)) round(raw + replayDelta) else round(raw)
    }

    private fun round(value: Float): Float {
        if (!value.isFinite()) return Float.NaN
        val scaled = value * 10f
        val rounded = if (value >= 0f) scaled + 0.5f else scaled
        return rounded.toInt() / 10f
    }
}
