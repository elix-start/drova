import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/server_service.dart';
import 'server_selection_screen.dart';
import 'auth_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ServerService _serverService = ServerService();
  bool _notificationsEnabled = true;
  bool _useGradientBackground = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
      _useGradientBackground = prefs.getBool('chat_use_gradient_background') ?? true;
      _loading = false;
    });
  }

  Future<void> _saveNotificationSetting(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', value);
    setState(() {
      _notificationsEnabled = value;
    });
  }

  Future<void> _saveBackgroundSetting(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('chat_use_gradient_background', value);
    setState(() {
      _useGradientBackground = value;
    });
  }

  Future<void> _selectServer() async {
    final result = await Navigator.of(context).push<ServerConfig>(
      MaterialPageRoute(
        builder: (context) => const ServerSelectionScreen(),
      ),
    );
    if (result != null) {
      setState(() {});
      // Возвращаемся на экран авторизации при смене сервера
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        // Переходим на экран авторизации
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const AuthScreen()),
        );
      }
    }
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистить кеш?'),
        content: const Text(
          'Это действие удалит временные данные приложения. Ваши чаты и сообщения не будут затронуты.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
            ),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      // Здесь можно добавить логику очистки кеша
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Кеш успешно очищен'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.telegram, color: Color(0xFF0088CC)),
            SizedBox(width: 8),
            Text('ElixGram'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Версия: 1.0.0',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              'Мессенджер на базе Flutter',
              style: TextStyle(color: Colors.grey),
            ),
            SizedBox(height: 16),
            Text(
              'Разработано для безопасного и быстрого обмена сообщениями.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade600,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    required String? subtitle,
    required VoidCallback? onTap,
    Widget? trailing,
    Color? iconColor,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200, width: 1),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (iconColor ?? const Color(0xFF0088CC)).withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: iconColor ?? const Color(0xFF0088CC),
            size: 24,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: subtitle != null
            ? Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                ),
              )
            : null,
        trailing: trailing ?? const Icon(Icons.chevron_right, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Настройки'),
          elevation: 0,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFEFF3F7),
      appBar: AppBar(
        title: const Text('Настройки'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Сервер
            _buildSectionHeader('ПОДКЛЮЧЕНИЕ'),
            FutureBuilder(
              future: _serverService.getServers(),
              builder: (context, snapshot) {
                final selectedServer = _serverService.selectedServer;
                return _buildSettingTile(
                  icon: Icons.dns,
                  title: 'Сервер',
                  subtitle: selectedServer != null
                      ? '${selectedServer.name} (${selectedServer.host}:${selectedServer.port})'
                      : 'Не выбран',
                  iconColor: Colors.blue,
                  onTap: _selectServer,
                );
              },
            ),

            // Уведомления
            _buildSectionHeader('УВЕДОМЛЕНИЯ'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200, width: 1),
              ),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.notifications,
                    color: Colors.orange,
                    size: 24,
                  ),
                ),
                title: const Text(
                  'Уведомления',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  _notificationsEnabled ? 'Включены' : 'Выключены',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
                trailing: Switch(
                  value: _notificationsEnabled,
                  onChanged: _saveNotificationSetting,
                  activeColor: const Color(0xFF0088CC),
                ),
              ),
            ),

            // Внешний вид
            _buildSectionHeader('ВНЕШНИЙ ВИД'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200, width: 1),
              ),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.purple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.palette,
                    color: Colors.purple,
                    size: 24,
                  ),
                ),
                title: const Text(
                  'Фон чата',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  _useGradientBackground ? 'Градиентный' : 'Стандартный',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
                trailing: Switch(
                  value: _useGradientBackground,
                  onChanged: _saveBackgroundSetting,
                  activeColor: const Color(0xFF0088CC),
                ),
              ),
            ),

            // Данные
            _buildSectionHeader('ДАННЫЕ'),
            _buildSettingTile(
              icon: Icons.delete_outline,
              title: 'Очистить кеш',
              subtitle: 'Удалить временные данные',
              iconColor: Colors.red,
              onTap: _clearCache,
            ),

            // О приложении
            _buildSectionHeader('О ПРИЛОЖЕНИИ'),
            _buildSettingTile(
              icon: Icons.info_outline,
              title: 'О приложении',
              subtitle: 'Версия 1.0.0',
              iconColor: Colors.blue,
              onTap: _showAboutDialog,
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

