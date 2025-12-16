import 'package:flutter/material.dart';
import '../services/server_service.dart';

class ServerSelectionScreen extends StatefulWidget {
  const ServerSelectionScreen({super.key});

  @override
  State<ServerSelectionScreen> createState() => _ServerSelectionScreenState();
}

class _ServerSelectionScreenState extends State<ServerSelectionScreen> {
  final ServerService _serverService = ServerService();
  List<ServerConfig> _servers = [];
  ServerConfig? _selectedServer;
  bool _loading = true;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _portController = TextEditingController(text: '3000');
  bool _showAddDialog = false;

  @override
  void initState() {
    super.initState();
    _loadServers();
  }

  Future<void> _loadServers() async {
    setState(() => _loading = true);
    await _serverService.initialize();
    final servers = await _serverService.getServers();
    final selected = _serverService.selectedServer;
    setState(() {
      _servers = servers;
      _selectedServer = selected;
      _loading = false;
    });
  }

  Future<void> _selectServer(ServerConfig server) async {
    // Если сервер уже выбран, не меняем
    if (_selectedServer?.name == server.name) {
      Navigator.of(context).pop();
      return;
    }

    await _serverService.selectServer(server);
    setState(() {
      _selectedServer = server;
    });
    if (mounted) {
      // Возвращаем выбранный сервер
      Navigator.of(context).pop(server);
    }
  }

  Future<void> _addServer() async {
    final name = _nameController.text.trim();
    final host = _hostController.text.trim();
    final portStr = _portController.text.trim();

    if (name.isEmpty || host.isEmpty || portStr.isEmpty) {
      _showError('Заполните все поля');
      return;
    }

    final port = int.tryParse(portStr);
    if (port == null || port < 1 || port > 65535) {
      _showError('Некорректный порт');
      return;
    }

    try {
      final newServer = ServerConfig(
        name: name,
        host: host,
        port: port,
      );
      await _serverService.addServer(newServer);
      _nameController.clear();
      _hostController.clear();
      _portController.text = '3000';
      setState(() => _showAddDialog = false);
      await _loadServers();
    } catch (e) {
      _showError(e.toString());
    }
  }

  Future<void> _deleteServer(ServerConfig server) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить сервер?'),
        content: Text('Вы уверены, что хотите удалить сервер "${server.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _serverService.removeServer(server);
        await _loadServers();
      } catch (e) {
        _showError(e.toString());
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Выбор сервера'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => setState(() => _showAddDialog = true),
            tooltip: 'Добавить сервер',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_showAddDialog)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      border: Border(
                        bottom: BorderSide(color: Colors.blue.shade200),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Добавить новый сервер',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Название',
                            hintText: 'Например: Мой сервер',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _hostController,
                                decoration: const InputDecoration(
                                  labelText: 'IP адрес',
                                  hintText: '192.168.1.1',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _portController,
                                decoration: const InputDecoration(
                                  labelText: 'Порт',
                                  hintText: '3000',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                keyboardType: TextInputType.number,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () {
                                setState(() => _showAddDialog = false);
                                _nameController.clear();
                                _hostController.clear();
                                _portController.text = '3000';
                              },
                              child: const Text('Отмена'),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: _addServer,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0088CC),
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Добавить'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _servers.isEmpty
                      ? const Center(
                          child: Text('Нет доступных серверов'),
                        )
                      : ListView.builder(
                          itemCount: _servers.length,
                          itemBuilder: (context, index) {
                            final server = _servers[index];
                            final isSelected = _selectedServer?.name == server.name;

                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              elevation: isSelected ? 4 : 1,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isSelected
                                      ? const Color(0xFF0088CC)
                                      : Colors.grey.shade300,
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isSelected
                                      ? const Color(0xFF0088CC)
                                      : Colors.grey.shade400,
                                  child: Icon(
                                    isSelected ? Icons.check : Icons.dns,
                                    color: Colors.white,
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        server.name,
                                        style: TextStyle(
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                    if (server.isDefault)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.shade100,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Text(
                                          'По умолчанию',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.blue,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    if (server.isTestMode)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.orange.shade100,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Text(
                                          'Офлайн',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.orange,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                subtitle: Text(
                                  '${server.host}:${server.port}',
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                trailing: (server.isDefault || server.isTestMode)
                                    ? null
                                    : IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        color: Colors.red,
                                        onPressed: () => _deleteServer(server),
                                      ),
                                onTap: () => _selectServer(server),
                                selected: isSelected,
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

