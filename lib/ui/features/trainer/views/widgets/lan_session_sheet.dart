import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../../data/services/lan_discovery_service.dart';
import '../../../../../domain/models/trainer_mode.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../student/views/student_screen.dart';
import '../../view_models/trainer_view_model.dart';

enum _LanTab { host, join }

/// Modal bottom sheet supporting both roles in one app:
/// - **Я тренер (Хост):** start/stop local server, show QR code, pick student side.
/// - **Я ученик (Войти):** 1-tap UDP auto-discovery of nearby trainer rooms + manual IP.
class LanSessionSheet extends StatefulWidget {
  const LanSessionSheet({super.key, required this.viewModel});

  final TrainerViewModel viewModel;

  @override
  State<LanSessionSheet> createState() => _LanSessionSheetState();
}

class _LanSessionSheetState extends State<LanSessionSheet> {
  _LanTab _tab = _LanTab.host;
  final LanDiscoveryService _discovery = LanDiscoveryService();
  List<DiscoveredTrainerRoom> _foundRooms = const [];
  final TextEditingController _ipController =
      TextEditingController(text: '192.168.43.1:8080');

  TrainerViewModel get viewModel => widget.viewModel;

  @override
  void dispose() {
    _discovery.stopListening();
    _ipController.dispose();
    super.dispose();
  }

  void _switchTab(_LanTab next) {
    if (_tab == next) return;
    setState(() => _tab = next);
    if (next == _LanTab.join) {
      _discovery.startListening((rooms) {
        if (mounted) setState(() => _foundRooms = rooms);
      });
    } else {
      _discovery.stopListening();
    }
  }

  void _openStudentScreen(String address) {
    final cleaned = address.trim();
    if (cleaned.isEmpty) return;
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudentScreen(hostAddress: cleaned),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final running = viewModel.isServerRunning;
        final clients = viewModel.connectedStudentsCount;

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.wifi_tethering_rounded, size: 22),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Локальная сеть (LAN)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (_tab == _LanTab.host)
                        _StatusPill(running: running, clients: clients),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<_LanTab>(
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      textStyle: WidgetStateProperty.all(
                        const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: _LanTab.host,
                        icon: Icon(Icons.podcasts_rounded, size: 16),
                        label: Text('Я тренер (Хост)'),
                      ),
                      ButtonSegment(
                        value: _LanTab.join,
                        icon: Icon(Icons.login_rounded, size: 16),
                        label: Text('Я ученик (Войти)'),
                      ),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => _switchTab(s.first),
                  ),
                  const SizedBox(height: 14),
                  if (_tab == _LanTab.host)
                    _buildHostTab(context)
                  else
                    _buildJoinTab(context),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHostTab(BuildContext context) {
    final running = viewModel.isServerRunning;
    final endpoint = viewModel.selectedEndpoint;
    final endpoints = viewModel.serverEndpoints;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (viewModel.serverError != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.redAccent.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              viewModel.serverError!,
              style: const TextStyle(fontSize: 12, color: Colors.redAccent),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (!running) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Подключите оба телефона к одному Wi-Fi или включите точку доступа (Hotspot). '
              'Друг на iPhone отсканирует QR-код, а друг на Android может подключиться прямо из этого приложения в 1 нажатие.',
              style: TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.4),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => viewModel.startLanServer(),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            icon: const Icon(Icons.qr_code_2_rounded),
            label: const Text(
              'Запустить сервер и показать QR',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ] else ...[
          if (endpoint != null) ...[
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: QrImageView(
                  data: endpoint.url,
                  version: QrVersions.auto,
                  size: 184,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF111111),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF111111),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      endpoint.url,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Скопировать ссылку',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: endpoint.url));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Ссылка скопирована'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Обновить IP-адрес',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: viewModel.refreshServerEndpoints,
                  ),
                ],
              ),
            ),
            if (endpoints.length > 1) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ep in endpoints)
                    ChoiceChip(
                      label: Text(
                        '${ep.interfaceName}: ${ep.ip}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: ep.url == endpoint.url,
                      onSelected: (_) => viewModel.selectEndpoint(ep),
                    ),
                ],
              ),
            ],
          ] else ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded,
                      color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Wi-Fi или точка доступа не найдены. Включите Wi-Fi / Hotspot и обновите.',
                      style: TextStyle(fontSize: 12, color: Colors.amber),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: Colors.amber),
                    onPressed: viewModel.refreshServerEndpoints,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Text(
            'За какой цвет играет ученик',
            style: TextStyle(fontSize: 12.5, color: Colors.white70),
          ),
          const SizedBox(height: 6),
          SegmentedButton<StudentSide>(
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            segments: const [
              ButtonSegment(value: StudentSide.black, label: Text('Чёрные')),
              ButtonSegment(value: StudentSide.white, label: Text('Белые')),
              ButtonSegment(value: StudentSide.both, label: Text('Любой')),
            ],
            selected: {viewModel.studentSide},
            onSelectionChanged: (set) => viewModel.setStudentSide(set.first),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Разрешить ученику рисовать стрелки',
              style: TextStyle(fontSize: 13.5),
            ),
            value: viewModel.studentArrowsEnabled,
            onChanged: (_) => viewModel.toggleStudentArrowsEnabled(),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: viewModel.stopLanServer,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: const Text('Остановить сервер'),
          ),
        ],
      ],
    );
  }

  Widget _buildJoinTab(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Найденные занятия рядом',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (_foundRooms.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Поиск комнаты тренера по Wi-Fi...\nУбедитесь, что у тренера запущен сервер.',
                    style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.35),
                  ),
                ),
              ],
            ),
          )
        else
          for (final room in _foundRooms) ...[
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _openStudentScreen(room.url),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.accent.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cast_connected_rounded,
                        color: AppTheme.accent, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            room.mode == 'practice'
                                ? 'Занятие тренера • Практика'
                                : 'Занятие тренера • Партия',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${room.ip}:${room.port}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.white60,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        size: 16, color: AppTheme.accent),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 14),
        const Text(
          'Или введите адрес вручную',
          style: TextStyle(fontSize: 12.5, color: Colors.white70),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ipController,
                keyboardType: TextInputType.url,
                style: const TextStyle(fontSize: 13.5, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: '192.168.1.10:8080',
                  filled: true,
                  fillColor: AppTheme.surfaceElevated,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: _openStudentScreen,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => _openStudentScreen(_ipController.text),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              child: const Text(
                'Войти',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.running, required this.clients});

  final bool running;
  final int clients;

  @override
  Widget build(BuildContext context) {
    final color = !running
        ? Colors.white38
        : (clients > 0 ? const Color(0xFF22C55E) : Colors.amber);

    final text = !running
        ? 'Выкл'
        : (clients == 0 ? 'Ждёт друга' : 'Подключено: $clients');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
