package br.com.brasizza.carbus_flutter

import app.jconfig.carbus.carinfo.AssistIds
import app.jconfig.carbus.carinfo.CabinTempSpec
import app.jconfig.carbus.carinfo.CarBus
import app.jconfig.carbus.carinfo.CarInfoProxy
import app.jconfig.carbus.carinfo.ClimateSwitch
import app.jconfig.carbus.carinfo.EnergyFlowIds
import app.jconfig.carbus.carinfo.FanSpec
import app.jconfig.carbus.carinfo.FcwLevel
import app.jconfig.carbus.carinfo.NewEnergyIds
import app.jconfig.carbus.carinfo.OutsideTempSpec
import app.jconfig.carbus.carinfo.RangeCodec
import app.jconfig.carbus.carinfo.ReadOnlyCounters
import app.jconfig.carbus.carinfo.RegenLevel
import app.jconfig.carbus.carinfo.TelemetryIds
import app.jconfig.carbus.carinfo.VDEventCarInfo
import app.jconfig.carbus.mock.MockCarBus
import com.desaysv.ivi.extra.project.carinfo.ReadOnlyID

/** Placeholder for mock sessions, whose bus is the shared mock. Never read. */
private object NoBus : CarBus {
    override fun sendItemValue(module: Int, id: Int, value: Int) = Unit
    override fun sendItemValues(module: Int, id: Int, values: IntArray) = Unit
    override fun getItemValue(module: Int, id: Int): Int = 0
}

/** How the plugin talks to the car. The wire names match the Dart `CarbusMode` enum. */
internal enum class CarbusMode(val wire: String) {
    AUTO("auto"),
    MOCK("mock"),
    HEAD_UNIT("headUnit");

    companion object {
        fun from(value: String?): CarbusMode = entries.firstOrNull { it.wire == value } ?: AUTO
    }
}

/**
 * One connection: the real [CarInfoProxy] or a seeded [MockCarBus].
 *
 * Every item id used here comes from jconfig-carbus (`TelemetryIds`, `CabinTempSpec`,
 * `OutsideTempSpec`, ...), so the decoding stays the library's, not a copy of it.
 */
internal class CarbusSession private constructor(
    val mode: CarbusMode,
    initialBus: CarBus,
    private val fellBackToMock: Boolean,
    private val emulator: Boolean
) {
    private val ownBus: CarBus = initialBus

    val isMock: Boolean get() = mode == CarbusMode.MOCK

    /**
     * The bus. Mock sessions share ONE simulated car per process: an app that also draws on the
     * instrument cluster runs two Flutter engines (two plugin instances), and a simulator driven
     * from one screen must move the car on both.
     */
    val bus: CarBus get() = if (isMock) sharedMock() else ownBus

    /** Back to the seeded parked car. Call on the io thread. */
    fun resetMock() {
        check(isMock) { "resetMock outside mock mode" }
        sharedMockBus = seededMockBus()
    }

    /** Mock only: a car with or without the ADAS package. Call on the io thread. */
    fun setMockAdas(present: Boolean) {
        check(isMock) { "setMockAdas outside mock mode" }
        (bus as MockCarBus).seedAdas(present)
    }

    fun status(): Map<String, Any?> = mapOf(
        "initialized" to true,
        "mode" to mode.wire,
        "connected" to bus.isServiceConnected(),
        "fellBackToMock" to fellBackToMock,
        "emulator" to emulator,
        "vendorClientBundled" to vendorClientBundled
    )

    /** One telemetry snapshot. Call on the io thread: on the car every read is a binder call. */
    fun readTelemetry(): Map<String, Any?> {
        val b = bus
        fun item(module: Int, id: Int): Int? = b.getItemValueOrNull(module, id)

        val cabinRaw = item(HVAC, CabinTempSpec.ITEM_READ)
        val passengerRaw = item(HVAC, CabinTempSpec.ITEM_PASSENGER_READ)
        // A raw 0 decodes to -55 °C: treat it as "no reading".
        val outsideRaw = item(HVAC, OutsideTempSpec.ITEM_ID)?.takeIf { it != 0 }

        return mapOf(
            "mode" to mode.wire,
            "connected" to b.isServiceConnected(),
            "timestampMs" to System.currentTimeMillis(),

            // Driving state (READONLY_INFO)
            "speedKmh" to item(READONLY, ReadOnlyID.ID_CAR_SPEED),
            // Speed candidates as raw VALUE arrays. ID_CAR_SPEED is only confirmed at rest; like the
            // ranges it may come as several bytes (a single read gets only the high byte, 0 below
            // 256). SPEED_GAUGE_DISPLAY (119) is undocumented; NEW_ENERGY 9 is "display speed" per
            // EnergyFlowIds but also ID_HCU_POWER_MODE. The Dart side decodes them (SpeedSource).
            "speedRaw" to b.getItemValues(READONLY, ReadOnlyID.ID_CAR_SPEED).toList(),
            "speedGaugeRaw" to b.getItemValues(READONLY, ReadOnlyID.ID_SPEED_GAUGE_DISPLAY).toList(),
            "displaySpeedRaw" to b.getItemValues(NEW_ENERGY, EnergyFlowIds.ITEM_DISPLAY_SPEED).toList(),
            // Engine coolant (ID_WATER_TEMPERATURE, undocumented): raw bytes, the Dart side decodes
            // them (CoolantDecoding). Most likely the CAN value, °C + 40.
            "coolantTempRaw" to b.getItemValues(READONLY, ReadOnlyID.ID_WATER_TEMPERATURE).toList(),
            "gearCode" to item(READONLY, TelemetryIds.ITEM_GEAR),
            "powerMode" to item(READONLY, TelemetryIds.ITEM_POWER_MODE),
            "handbrakeApplied" to item(READONLY, ReadOnlyID.ID_HANDBRAKE_STATE)?.let { it == 1 },
            // 1 = combustion engine running (unverified on a car).
            "engineRunning" to item(READONLY, ReadOnlyID.ID_ENGINE_STATE)?.let { it == 1 },
            "fuelRangeKm" to RangeCodec.fuelRangeKm(b.getItemValues(READONLY, TelemetryIds.ITEM_RANGE_KM)),
            "fuelPercent" to RangeCodec.fuelPercent(
                b.getItemValues(READONLY, TelemetryIds.ITEM_FUEL_PERCENT),
                item(READONLY, TelemetryIds.ITEM_FUEL_PERCENT)
            ),
            "odometerKm" to ReadOnlyCounters.odometerKm(b),

            // Battery and hybrid (NEW_ENERGY)
            "batterySoc" to item(NEW_ENERGY, TelemetryIds.ITEM_BATTERY_SOC),
            "batteryHealth" to item(NEW_ENERGY, TelemetryIds.ITEM_BATTERY_HEALTH),
            "electricRangeKm" to RangeCodec.electricRangeKm(
                b.getItemValues(NEW_ENERGY, TelemetryIds.ITEM_ELECTRIC_RANGE_KM)
            ),
            "driveMode" to item(NEW_ENERGY, TelemetryIds.ITEM_DRIVE_MODE),
            "energyFlowMode" to item(NEW_ENERGY, EnergyFlowIds.ITEM_ENERGY_FLOW_MODE),
            "regenLevel" to RegenLevel.fromStatus(item(NEW_ENERGY, NewEnergyIds.ITEM_ENERGY_RECYCLE_LEVEL))?.name,

            // Climate (HVAC)
            "cabinTempC" to cabinRaw?.let(CabinTempSpec::toCelsius),
            "passengerTempC" to passengerRaw?.let(CabinTempSpec::toCelsius),
            "outsideTempC" to outsideRaw?.let(OutsideTempSpec::toCelsius),
            "fanLevel" to item(HVAC, FanSpec.ITEM_READ),
            "climateOn" to ClimateSwitch.POWER.isOn(item(HVAC, ClimateSwitch.POWER.item)),
            "recirculation" to ClimateSwitch.RECIRCULATION.isOn(item(HVAC, ClimateSwitch.RECIRCULATION.item))
        ) + readAdas(b)
    }

    /**
     * Driver-assist switch states (CAR_SETTING). These are the settings, not live ADAS data:
     * the car reports whether each function is enabled, not what it is seeing.
     *
     * An item the car lacks reads 0, the same as "off" (AssistIds KDoc), so a car without ADAS
     * cannot be told apart from one with everything switched off. `adasDetected` is therefore
     * "at least one assist function reads on".
     */
    private fun readAdas(b: CarBus): Map<String, Any?> {
        fun on(id: Int): Boolean? = AssistIds.isOn(id, b.getItemValueOrNull(CAR_SETTING, id))
        val fcw = FcwLevel.of(b.getItemValues(CAR_SETTING, FcwLevel.ITEM))
        val aeb = on(AssistIds.ITEM_AEB)
        val ldw = on(AssistIds.ITEM_LANE_DEPARTURE_WARNING)
        val elk = on(AssistIds.ITEM_EMERGENCY_LANE_KEEPING)
        val ldp = on(AssistIds.ITEM_LANE_DEPARTURE_PREVENTION)
        val detected = (fcw != null && fcw != FcwLevel.OFF) || listOf(aeb, ldw, elk, ldp).any { it == true }
        return mapOf(
            "adasDetected" to detected,
            "aebOn" to aeb,
            "fcwLevel" to fcw?.name,
            "laneDepartureWarningOn" to ldw,
            "emergencyLaneKeepingOn" to elk,
            "laneDeparturePreventionOn" to ldp,
            "autoHoldOn" to on(AssistIds.ITEM_AUTO_HOLD)
        )
    }

    companion object {
        private const val READONLY = VDEventCarInfo.MODULE_READONLY_INFO
        private const val NEW_ENERGY = VDEventCarInfo.MODULE_NEW_ENERGY
        private const val HVAC = VDEventCarInfo.MODULE_HVAC
        private const val CAR_SETTING = VDEventCarInfo.MODULE_CAR_SETTING

        /** Process-wide simulated car; only touched on the shared io thread. */
        @Volatile
        private var sharedMockBus: MockCarBus? = null

        private fun sharedMock(): MockCarBus = sharedMockBus ?: seededMockBus().also { sharedMockBus = it }

        fun mock(fellBack: Boolean, emulator: Boolean) =
            CarbusSession(CarbusMode.MOCK, NoBus, fellBack, emulator)

        fun headUnit(emulator: Boolean) =
            CarbusSession(CarbusMode.HEAD_UNIT, CarInfoProxy, fellBackToMock = false, emulator = emulator)

        fun notInitializedStatus(): Map<String, Any?> = mapOf(
            "initialized" to false,
            "mode" to null,
            "connected" to false,
            "fellBackToMock" to false,
            "emulator" to false,
            "vendorClientBundled" to vendorClientBundled
        )

        /** The head unit's client class that jconfig-carbus's CarInfoProxy facade loads by reflection. */
        const val VENDOR_CLIENT_CLASS = "com.desaysv.ivi.extra.project.carinfo.proxy.CarInfoProxy"

        /**
         * Whether vdbus-client is packaged in this APK. The head unit has no copy of it to load:
         * without it CarInfoProxy reports itself unavailable and every read silently returns
         * nothing (see "The vendor client goes inside your APK" in jconfig-carbus).
         */
        val vendorClientBundled: Boolean by lazy {
            runCatching {
                Class.forName(VENDOR_CLIENT_CLASS, false, CarbusSession::class.java.classLoader)
            }.isSuccess
        }

        /**
         * MockCarBus seeds a parked car (gear P, speed 0, 22 °C, fan 3). This adds what the
         * telemetry screen needs on top: a PHEV at 80 % with fuel and electric range.
         */
        fun seededMockBus(): MockCarBus = MockCarBus().apply {
            sendItemValue(NEW_ENERGY, TelemetryIds.ITEM_BATTERY_SOC, 80)
            sendItemValue(NEW_ENERGY, TelemetryIds.ITEM_BATTERY_HEALTH, 100)
            sendItemValue(NEW_ENERGY, TelemetryIds.ITEM_DRIVE_MODE, 1) // Normal
            sendItemValue(NEW_ENERGY, EnergyFlowIds.ITEM_ENERGY_FLOW_MODE, EnergyFlowIds.ENERGY_FLOW_MODE_STANDBY)
            // The mock translates the command into the status code the car reports.
            sendItemValue(NEW_ENERGY, NewEnergyIds.ITEM_ENERGY_RECYCLE_LEVEL, RegenLevel.MEDIUM.command)
            sendItemValue(READONLY, TelemetryIds.ITEM_POWER_MODE, 4) // on
            sendItemValue(READONLY, ReadOnlyID.ID_HANDBRAKE_STATE, 1)
            sendItemValue(HVAC, OutsideTempSpec.ITEM_ID, (25 + OutsideTempSpec.RAW_OFFSET) * OutsideTempSpec.RAW_STEPS_PER_DEGREE)
            sendItemValues(READONLY, TelemetryIds.ITEM_RANGE_KM, be16(450))
            sendItemValues(READONLY, TelemetryIds.ITEM_FUEL_PERCENT, be16(450)) // 45.0 %, tenths
            sendItemValues(NEW_ENERGY, TelemetryIds.ITEM_ELECTRIC_RANGE_KM, be16(85))
            sendItemValues(READONLY, ReadOnlyCounters.ITEM_GRAND_TOTAL_KM, be32(12_345))
            sendItemValue(READONLY, ReadOnlyID.ID_WATER_TEMPERATURE, 90 + 40) // warm engine, °C + 40
            seedAdas(present = true)
        }

        /**
         * Mock ADAS: [present] = a car with the camera/radar package and its functions on;
         * false = a car without it (switches read 0, FCW has no values).
         */
        fun MockCarBus.seedAdas(present: Boolean) {
            val switch = if (present) 1 else 0
            for (id in listOf(
                AssistIds.ITEM_AEB,
                AssistIds.ITEM_LANE_DEPARTURE_WARNING,
                AssistIds.ITEM_EMERGENCY_LANE_KEEPING,
                AssistIds.ITEM_LANE_DEPARTURE_PREVENTION,
            )) {
                sendItemValue(CAR_SETTING, id, switch)
            }
            sendItemValues(CAR_SETTING, FcwLevel.ITEM, if (present) intArrayOf(1, 1) else IntArray(0))
        }

        private fun be16(value: Int) = intArrayOf((value shr 8) and 0xFF, value and 0xFF)

        private fun be32(value: Int) = intArrayOf(
            (value shr 24) and 0xFF,
            (value shr 16) and 0xFF,
            (value shr 8) and 0xFF,
            value and 0xFF
        )
    }
}
