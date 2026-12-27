// JugglucoNG (GPL-3) SibionicsAlgorithm.kt icindeki iki veri sinifi.
package tk.glucodata.drivers.sibionics

internal data class SibionicsChemicalSignal(
    val mmol: Float,
    val qualityFlags: Int,
)

internal data class SibionicsSensorObservation(
    val calibratedMmol: Float,
    val chemicalMmol: Float,
    val sensorStateCompensationMmol: Float,
    val qualityFlags: Int,
    val factorySensitivity: Float,
    val activeSensitivity: Float,
    val sensorAgeMinutes: Int,
    val family: Int,
)
