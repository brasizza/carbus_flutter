import 'dart:async';
import 'dart:math' as math;

import 'package:carbus_flutter/carbus_flutter.dart';
import 'package:flutter/material.dart';

void main() => runApp(const CarbusExampleApp());

class CarbusExampleApp extends StatelessWidget {
  const CarbusExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'carbus_flutter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF3DDC97),
        scaffoldBackgroundColor: const Color(0xFF0E1116),
        useMaterial3: true,
      ),
      home: const TelemetryPage(),
    );
  }
}

class TelemetryPage extends StatefulWidget {
  const TelemetryPage({super.key});

  @override
  State<TelemetryPage> createState() => _TelemetryPageState();
}

class _TelemetryPageState extends State<TelemetryPage> {
  CarbusStatus? _status;
  CarTelemetry? _telemetry;
  Object? _error;
  StreamSubscription<CarTelemetry>? _subscription;
  final _simulator = DriveSimulator();

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final status = await Carbus.initialize(debugLogging: true);
      if (!mounted) return;
      setState(() => _status = status);
      _subscription =
          Carbus.telemetry(interval: const Duration(milliseconds: 250)).listen(
            (t) => setState(() => _telemetry = t),
            onError: (Object e) => setState(() => _error = e),
          );
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _simulator.stop();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _telemetry;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(status: _status),
              const SizedBox(height: 16),
              if (_error != null)
                Text(
                  'Erro: $_error',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              if (t == null && _error == null)
                const Expanded(
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (t != null) Expanded(child: _Dashboard(t: t)),
              if (t != null && t.isMock) ...[
                const SizedBox(height: 12),
                _MockControls(
                  simulator: _simulator,
                  onChanged: () => setState(() {}),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.status});

  final CarbusStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    String label;
    Color color;
    if (s == null) {
      (label, color) = ('conectando…', Colors.grey);
    } else if (!s.vendorClientBundled && !s.emulator) {
      (label, color) = ('MOCK (vdbus-client fora do APK)', Colors.redAccent);
    } else if (s.fellBackToMock) {
      (label, color) = ('MOCK (central não respondeu)', Colors.orangeAccent);
    } else if (s.isMock) {
      (label, color) = ('MOCK', Colors.amberAccent);
    } else if (s.connected) {
      (label, color) = ('CENTRAL', const Color(0xFF3DDC97));
    } else {
      (label, color) = ('CENTRAL (desconectada)', Colors.redAccent);
    }
    return Row(
      children: [
        const Icon(Icons.directions_car_filled_rounded, size: 28),
        const SizedBox(width: 10),
        Text('carbus_flutter', style: Theme.of(context).textTheme.titleLarge),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.6)),
          ),
          child: Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.t});

  final CarTelemetry t;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _InfoCard(
        icon: Icons.route_rounded,
        title: 'Autonomia',
        rows: {
          'Total': _km(t.totalRangeKm),
          'Combustível': _km(t.fuelRangeKm),
          'Elétrica': _km(t.electricRangeKm),
          'Tanque': t.fuelPercent == null ? '–' : '${t.fuelPercent}%',
        },
      ),
      _InfoCard(
        icon: Icons.ac_unit_rounded,
        title: 'Clima',
        rows: {
          'Motorista': t.cabinTempLabel,
          'Passageiro': t.passengerTempLabel,
          'Externa': t.outsideTempC == null ? '–' : '${t.outsideTempC}°',
          'Ventilação': t.climateOn == false
              ? 'desligado'
              : '${t.fanLevel ?? '–'}',
        },
      ),
      _InfoCard(
        icon: Icons.bolt_rounded,
        title: 'Energia',
        rows: {
          'Modo': t.driveMode.label,
          'Regeneração': t.regenLevel?.label ?? '–',
          'Fluxo': t.energyFlowMode?.toString() ?? '–',
          'Saúde bateria': t.batteryHealth == null
              ? '–'
              : '${t.batteryHealth}%',
        },
      ),
      _InfoCard(
        icon: Icons.info_outline_rounded,
        title: 'Carro',
        rows: {
          'Ignição': t.isPowerOn ? 'ligada' : 'desligada',
          'Freio de mão': switch (t.handbrakeApplied) {
            true => 'puxado',
            false => 'solto',
            null => '–',
          },
          'Hodômetro': t.odometerKm == null
              ? '–'
              : '${t.odometerKm!.round()} km',
        },
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 800;
        final hero = Row(
          children: [
            Expanded(child: _SpeedPanel(t: t)),
            const SizedBox(width: 16),
            _BatteryRing(soc: t.batterySoc, electricRangeKm: t.electricRangeKm),
          ],
        );
        final grid = GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: wide ? 2 : 1,
            mainAxisExtent: 164,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          children: cards,
        );
        return wide
            ? Row(
                children: [
                  Expanded(flex: 5, child: hero),
                  const SizedBox(width: 20),
                  Expanded(flex: 6, child: grid),
                ],
              )
            : Column(
                children: [
                  SizedBox(height: 220, child: hero),
                  const SizedBox(height: 16),
                  Expanded(child: grid),
                ],
              );
      },
    );
  }

  static String _km(int? km) => km == null ? '–' : '$km km';
}

class _SpeedPanel extends StatelessWidget {
  const _SpeedPanel({required this.t});

  final CarTelemetry t;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: (t.speedKmh ?? 0).toDouble()),
          duration: const Duration(milliseconds: 300),
          builder: (context, value, _) => Text(
            value.round().toString(),
            style: const TextStyle(
              fontSize: 96,
              fontWeight: FontWeight.w200,
              height: 1,
            ),
          ),
        ),
        Text(
          'km/h',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
        ),
        const SizedBox(height: 20),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final gear in [Gear.p, Gear.r, Gear.n, Gear.d])
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: gear == t.gear
                        ? accent
                        : Colors.white.withValues(alpha: 0.06),
                  ),
                  child: Text(
                    gear.label,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: gear == t.gear ? Colors.black : Colors.white54,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BatteryRing extends StatelessWidget {
  const _BatteryRing({required this.soc, required this.electricRangeKm});

  final int? soc;
  final int? electricRangeKm;

  @override
  Widget build(BuildContext context) {
    final value = (soc ?? 0) / 100;
    final color = Color.lerp(Colors.redAccent, const Color(0xFF3DDC97), value)!;
    return SizedBox(
      width: 170,
      height: 170,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: const Duration(milliseconds: 600),
        builder: (context, animated, _) => CustomPaint(
          painter: _RingPainter(animated, color),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  soc == null ? '–' : '$soc%',
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  electricRangeKm == null
                      ? 'bateria'
                      : '$electricRangeKm km EV',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(10);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..color = Colors.white.withValues(alpha: 0.08);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [color.withValues(alpha: 0.4), color],
      ).createShader(rect);
    canvas.drawArc(rect, 0, 2 * math.pi, false, track);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * value.clamp(0.0, 1.0),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.rows,
  });

  final IconData icon;
  final String title;
  final Map<String, String> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          for (final entry in rows.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                children: [
                  Text(
                    entry.key,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                  const Spacer(),
                  Text(entry.value),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MockControls extends StatelessWidget {
  const _MockControls({required this.simulator, required this.onChanged});

  final DriveSimulator simulator;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Simulador:',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        ),
        for (final gear in [Gear.p, Gear.r, Gear.n, Gear.d])
          OutlinedButton(
            onPressed: simulator.running
                ? null
                : () => CarbusMock.setGear(gear),
            child: Text(gear.label),
          ),
        FilledButton.icon(
          onPressed: () {
            if (simulator.running) {
              simulator.stop();
            } else {
              simulator.start();
            }
            onChanged();
          },
          icon: Icon(
            simulator.running ? Icons.stop_rounded : Icons.play_arrow_rounded,
          ),
          label: Text(simulator.running ? 'Parar' : 'Simular direção'),
        ),
        TextButton(
          onPressed: () {
            simulator.stop();
            CarbusMock.reset();
            onChanged();
          },
          child: const Text('Resetar'),
        ),
      ],
    );
  }
}

/// Drives the mock car: D, speed going up and down, regeneration when
/// slowing, battery slowly draining.
class DriveSimulator {
  Timer? _timer;
  double _t = 0;
  int _lastSpeed = 0;
  double _soc = 80;

  bool get running => _timer != null;

  void start() {
    if (_timer != null) return;
    _t = 0;
    CarbusMock.setHandbrake(false);
    CarbusMock.setGear(Gear.d);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _step());
  }

  Future<void> _step() async {
    _t += 0.05;
    final speed = ((math.sin(_t) * 0.5 + 0.5) * 90).round();
    final braking = speed < _lastSpeed;
    _lastSpeed = speed;
    _soc = math.max(5, _soc - 0.02);
    await CarbusMock.setSpeed(speed);
    await CarbusMock.setEnergyFlowMode(speed == 0 ? 0 : (braking ? 13 : 2));
    await CarbusMock.setBatterySoc(_soc.round());
    await CarbusMock.setElectricRangeKm((_soc * 1.06).round());
  }

  void stop() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    _lastSpeed = 0;
    CarbusMock.setSpeed(0);
    CarbusMock.setEnergyFlowMode(0);
    CarbusMock.setGear(Gear.p);
    CarbusMock.setHandbrake(true);
  }
}
