package br.com.rotalucro.core

data class Offer(
    val value: Double,
    val distanceKm: Double,
    val minutes: Int? = null,
    val pickup: String? = null,
    val dropoff: String? = null,
    /** true quando os km vieram da soma de vários trechos (conferir). */
    val distanceSummed: Boolean = false,
    val rawText: String = "",
)

enum class Modal { BIKE, MOTO }

/** Valores padrão são apenas exemplos: o entregador deve ajustar. */
data class BikeCosts(
    val tirePrice: Double = 90.0, val tireLifeKm: Double = 3000.0,
    val tubePrice: Double = 25.0, val tubeLifeKm: Double = 1500.0,
    val brakePrice: Double = 30.0, val brakeLifeKm: Double = 1500.0,
    val foodPerKm: Double = 0.0,
) {
    fun perKm() = tirePrice / tireLifeKm.atLeastOne() + tubePrice / tubeLifeKm.atLeastOne() +
        brakePrice / brakeLifeKm.atLeastOne() + foodPerKm
}

data class MotoCosts(
    val fuelPricePerLiter: Double = 6.30, val kmPerLiter: Double = 40.0,
    val oilPrice: Double = 45.0, val oilIntervalKm: Double = 1500.0,
    val maintenancePerMonth: Double = 120.0, val insurancePerMonth: Double = 80.0,
    val kmPerMonth: Double = 2000.0,
) {
    fun perKm() = fuelPricePerLiter / kmPerLiter.atLeastOne() +
        oilPrice / oilIntervalKm.atLeastOne() +
        (maintenancePerMonth + insurancePerMonth) / kmPerMonth.atLeastOne()
}

private fun Double.atLeastOne() = if (this < 1.0) 1.0 else this

data class Profile(
    val modal: Modal = Modal.MOTO,
    val bike: BikeCosts = BikeCosts(),
    val moto: MotoCosts = MotoCosts(),
    val dailyGoal: Double = 100.0,
    /** R$/km (bruto) para ficar verde. */
    val targetPerKm: Double = 2.00,
    /** R$/km (bruto) abaixo do qual é vermelho. */
    val floorPerKm: Double = 1.50,
    /** Valor ofertado mínimo aceitável. */
    val minValue: Double = 7.00,
    /** Lucro líquido mínimo para ficar verde. */
    val minNetProfit: Double = 6.00,
    val bikeSpeedKmh: Double = 14.0,
    val motoSpeedKmh: Double = 25.0,
    /** Espera média na coleta, usada quando o card não informa tempo. */
    val pickupWaitMin: Int = 8,
    val blockedAreas: List<String> = emptyList(),
) {
    val costPerKm: Double get() = if (modal == Modal.BIKE) bike.perKm() else moto.perKm()
    val speedKmh: Double get() = if (modal == Modal.BIKE) bikeSpeedKmh else motoSpeedKmh
}

enum class Light { GREEN, YELLOW, RED }

data class Evaluation(
    val cost: Double,
    val netProfit: Double,
    val grossPerKm: Double,
    val netPerHour: Double,
    val minutes: Int,
    val light: Light,
    val blockedArea: String? = null,
)
