import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';
import '../services/ws_service.dart';
import '../services/server_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.currentUserId,
    required this.currentUsername,
    required this.peer,
    required this.wsService,
  });

  final int currentUserId;
  final String currentUsername;
  final UserSummary peer;
  final WsService wsService;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _messageFocusNode = FocusNode();
  final List<_Message> _messages = [];
  late StreamSubscription<Map<String, dynamic>> _sub;
  final ApiService _api = ApiService();
  bool _loadingHistory = true;
  bool _loadingMore = false;
  bool _hasMoreMessages = true;
  int _currentOffset = 0;
  static const int _messagesPerPage = 50;
  bool _useGradientBackground = true;
  late AnimationController _inputAnimationController;
  late Animation<double> _inputScaleAnimation;
  late AnimationController _sendButtonAnimationController;
  late Animation<double> _sendButtonFadeAnimation;
  late Animation<double> _sendButtonSlideAnimation;

  @override
  void initState() {
    super.initState();
    _inputAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _inputScaleAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(
        parent: _inputAnimationController,
        curve: Curves.easeInOut,
      ),
    );
    
    _sendButtonAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _sendButtonFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _sendButtonAnimationController,
        curve: Curves.easeInOut,
      ),
    );
    _sendButtonSlideAnimation = Tween<double>(begin: -30.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _sendButtonAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );
    
    _messageFocusNode.addListener(() {
      if (_messageFocusNode.hasFocus) {
        // Плавная анимация при открытии клавиатуры
        _inputAnimationController.forward().then((_) {
          Future.delayed(const Duration(milliseconds: 150), () {
            if (mounted) {
              _inputAnimationController.reverse();
            }
          });
        });
      }
    });
    
    _messageController.addListener(() {
      final hasText = _messageController.text.trim().isNotEmpty;
      if (hasText && !_sendButtonAnimationController.isAnimating) {
        if (_sendButtonAnimationController.value < 1.0) {
          _sendButtonAnimationController.forward();
        }
      } else if (!hasText && !_sendButtonAnimationController.isAnimating) {
        if (_sendButtonAnimationController.value > 0.0) {
          _sendButtonAnimationController.reverse();
        }
      }
      setState(() {}); // Обновляем UI
    });
    
    _loadBackgroundPreference();
    _loadHistory();
    _scrollController.addListener(_onScroll);
    _sub = widget.wsService.messages.listen((data) {
      if (!mounted) return;
      final senderId = data['senderId'] as int?;
      final receiverId = data['receiverId'] as int?;
      final text = data['text'] as String?;
      final timestamp = data['timestamp'] as String?;

      if (senderId == null || receiverId == null || text == null) return;

      // Проверяем, относится ли сообщение к этому чату
      // Учитываем бота Echo (ID = -1) для тестового режима
      final isForThisChat =
          (senderId == widget.currentUserId && receiverId == widget.peer.id) ||
              (senderId == widget.peer.id && receiverId == widget.currentUserId) ||
              (senderId == -1 && receiverId == widget.currentUserId && widget.peer.id == -1) ||
              (senderId == widget.currentUserId && receiverId == -1 && widget.peer.id == -1);

      if (isForThisChat) {
        setState(() {
          _messages.add(
            _Message(
              text: text,
              isMine: senderId == widget.currentUserId,
              isFromBot: senderId == -1,
              timestamp: timestamp ?? DateTime.now().toIso8601String(),
            ),
          );
        });
        // Прокручиваем вниз при получении нового сообщения
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Перезагружаем настройки при возврате на экран
    _loadBackgroundPreference();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _sub.cancel();
    _messageController.dispose();
    _messageFocusNode.dispose();
    _inputAnimationController.dispose();
    _sendButtonAnimationController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Загружаем старые сообщения когда пользователь прокрутил вверх
    if (_scrollController.position.pixels <= 200 &&
        !_loadingMore &&
        _hasMoreMessages) {
      _loadMoreMessages();
    }
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
      _currentOffset = 0;
      _hasMoreMessages = true;
    });

    try {
      final list = await _api.getMessages(
        userId: widget.currentUserId,
        peerId: widget.peer.id,
        limit: _messagesPerPage,
        offset: 0,
      );

      // сервер отдает по timestamp DESC, разворачиваем
      final history = list.reversed.map((e) {
        final senderId = e['sender_id'] as int;
        final text = e['message'] as String;
        final ts = e['timestamp']?.toString() ?? '';
        return _Message(
          text: text,
          isMine: senderId == widget.currentUserId,
          isFromBot: senderId == -1,
          timestamp: ts,
        );
      }).toList();

      setState(() {
        _messages.clear();
        _messages.addAll(history);
        _currentOffset = list.length;
        _hasMoreMessages = list.length >= _messagesPerPage;
      });

      // Прокручиваем вниз после загрузки начальной истории
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients && _messages.isNotEmpty) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    } catch (_) {
      // можно добавить отображение ошибки
    } finally {
      setState(() {
        _loadingHistory = false;
      });
    }
  }

  Future<void> _loadMoreMessages() async {
    if (_loadingMore || !_hasMoreMessages) return;

    setState(() {
      _loadingMore = true;
    });

    try {
      final list = await _api.getMessages(
        userId: widget.currentUserId,
        peerId: widget.peer.id,
        limit: _messagesPerPage,
        offset: _currentOffset,
      );

      if (list.isEmpty) {
        setState(() {
          _hasMoreMessages = false;
        });
        return;
      }

      // Сохраняем текущую позицию прокрутки
      final previousMaxScroll = _scrollController.position.maxScrollExtent;

      // сервер отдает по timestamp DESC, разворачиваем
      final olderMessages = list.reversed.map((e) {
        final senderId = e['sender_id'] as int;
        final text = e['message'] as String;
        final ts = e['timestamp']?.toString() ?? '';
        return _Message(
          text: text,
          isMine: senderId == widget.currentUserId,
          isFromBot: senderId == -1,
          timestamp: ts,
        );
      }).toList();

      setState(() {
        // Добавляем старые сообщения в начало списка
        _messages.insertAll(0, olderMessages);
        _currentOffset += list.length as int;
        _hasMoreMessages = list.length >= _messagesPerPage;
      });

      // Восстанавливаем позицию прокрутки после добавления сообщений
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          final newMaxScroll = _scrollController.position.maxScrollExtent;
          final scrollDifference = newMaxScroll - previousMaxScroll;
          _scrollController.jumpTo(_scrollController.position.pixels + scrollDifference);
        }
      });
    } catch (_) {
      // можно добавить отображение ошибки
    } finally {
      setState(() {
        _loadingMore = false;
      });
    }
  }

  Future<void> _loadBackgroundPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _useGradientBackground = prefs.getBool('chat_use_gradient_background') ?? true;
      });
    }
  }

  void _send() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    widget.wsService.sendMessage(
      receiverId: widget.peer.id,
      text: text,
    );

    _messageController.clear();
  }

  String _formatTime(String timestamp) {
    try {
      final dt = DateTime.parse(timestamp);
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.3),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: CircleAvatar(
                radius: 22,
                backgroundImage: widget.peer.avatarUrl != null && widget.peer.avatarUrl!.isNotEmpty
                    ? NetworkImage(widget.peer.avatarUrl!)
                    : null,
                backgroundColor: widget.peer.id == -1 
                    ? const Color(0xFF2196F3)
                    : const Color(0xFF0088CC),
                child: widget.peer.avatarUrl == null || widget.peer.avatarUrl!.isEmpty
                    ? Text(
                        widget.peer.id == -1 
                            ? '🤖'
                            : widget.peer.username.substring(0, 1).toUpperCase(),
                        style: TextStyle(
                          fontSize: widget.peer.id == -1 ? 20 : 18,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.peer.id == -1 ? 'Echo Bot' : widget.peer.username,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.peer.id == -1) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.25),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                              width: 1,
                            ),
                          ),
                          child: const Text(
                            'BOT',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (widget.peer.id == -1)
                    const SizedBox(height: 2),
                  if (widget.peer.id == -1)
                    Text(
                      'Отвечает вашим сообщением',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withOpacity(0.85),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Container(
            decoration: _useGradientBackground
            ? BoxDecoration(
                color: const Color(0xFFE5DDD5), // Telegram-стиль: пастельный бежевый фон
              )
            : const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/assets/chat_background.png'),
                  fit: BoxFit.cover,
                  opacity: 0.4, // Полупрозрачный паттерн
                ),
              ),
        child: Column(
          children: [
            Expanded(
              child: _loadingHistory
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 12),
                      reverse: false,
                      itemCount: _messages.length + (_loadingMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        // Индикатор загрузки старых сообщений
                        if (index == 0 && _loadingMore) {
                          return const Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        
                        final messageIndex = _loadingMore ? index - 1 : index;
                        final msg = _messages[messageIndex];
                        final isNextSameSender = messageIndex + 1 < _messages.length
                            ? _messages[messageIndex + 1].isMine == msg.isMine
                            : false;
                        final isPrevSameSender = messageIndex > 0
                            ? _messages[messageIndex - 1].isMine == msg.isMine
                            : false;

                        final align = msg.isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft;
                        
                        // Telegram-стиль: точные цвета как на скриншоте
                        final bubbleColor = msg.isMine
                            ? const Color(0xFFDCF8C6) // Светло-зеленый для своих сообщений (Telegram-стиль)
                            : msg.isFromBot
                                ? const Color(0xFFE3F2FD) // Голубой для бота
                                : Colors.white; // Белый для чужих сообщений

                        // Telegram-стиль: скругленные углы с учетом группировки
                        // Для последнего сообщения в группе добавляем хвостик
                        final isLastInGroup = !isNextSameSender;
                        final borderRadius = BorderRadius.only(
                          topLeft: const Radius.circular(12),
                          topRight: const Radius.circular(12),
                          bottomLeft: msg.isMine
                              ? (isLastInGroup
                                  ? const Radius.circular(12)
                                  : const Radius.circular(4))
                              : (isLastInGroup
                                  ? const Radius.circular(12)
                                  : const Radius.circular(4)),
                          bottomRight: msg.isMine
                              ? (isLastInGroup
                                  ? const Radius.circular(12)
                                  : const Radius.circular(4))
                              : (isLastInGroup
                                  ? const Radius.circular(12)
                                  : const Radius.circular(4)),
                        );

                        return Padding(
                          padding: EdgeInsets.only(
                            left: msg.isMine ? 60 : 12,
                            right: msg.isMine ? 12 : 60,
                            top: isPrevSameSender ? 1 : 6,
                            bottom: 2,
                          ),
                          child: Column(
                            crossAxisAlignment: msg.isMine
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              if (!isPrevSameSender && !msg.isMine) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                      left: 0, top: 0, bottom: 6),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.1),
                                            blurRadius: 4,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: CircleAvatar(
                                        radius: 18,
                                        backgroundImage: widget.peer.avatarUrl != null && widget.peer.avatarUrl!.isNotEmpty
                                            ? NetworkImage(widget.peer.avatarUrl!)
                                            : null,
                                        backgroundColor: widget.peer.id == -1 
                                            ? const Color(0xFF2196F3)
                                            : const Color(0xFF0088CC),
                                        child: widget.peer.avatarUrl == null || widget.peer.avatarUrl!.isEmpty
                                            ? Text(
                                                widget.peer.id == -1 
                                                    ? '🤖'
                                                    : widget.peer.username
                                                        .substring(0, 1)
                                                        .toUpperCase(),
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: widget.peer.id == -1 ? 20 : 16,
                                                ),
                                              )
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              widget.peer.id == -1 ? 'Echo Bot' : widget.peer.username,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: widget.peer.id == -1 
                                                    ? const Color(0xFF2196F3)
                                                    : Colors.grey.shade800,
                                              ),
                                            ),
                                            if (widget.peer.id == -1) ...[
                                              const SizedBox(width: 4),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF2196F3).withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: const Color(0xFF2196F3).withOpacity(0.3),
                                                    width: 1,
                                                  ),
                                                ),
                                                child: const Text(
                                                  'BOT',
                                                  style: TextStyle(
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF2196F3),
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          _formatTime(msg.timestamp),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade500,
                                            fontWeight: FontWeight.w400,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: msg.isMine
                                  ? MainAxisAlignment.end
                                  : MainAxisAlignment.start,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
                                      constraints: BoxConstraints(
                                        maxWidth: MediaQuery.of(context)
                                                .size
                                                .width *
                                            0.7,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: bubbleColor,
                                        borderRadius: borderRadius,
                                        border: msg.isFromBot
                                            ? Border.all(
                                                color: const Color(0xFF2196F3).withOpacity(0.3),
                                                width: 1.5,
                                              )
                                            : null,
                                        boxShadow: [
                                          // Telegram-стиль: легкие тени
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.05),
                                            blurRadius: 2,
                                            offset: const Offset(0, 1),
                                            spreadRadius: 0,
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              msg.text,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                color: msg.isMine
                                                    ? const Color(0xFF000000)
                                                    : const Color(0xFF000000),
                                                height: 1.4,
                                                letterSpacing: 0.1,
                                                fontWeight: FontWeight.w400,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                _formatTime(msg.timestamp),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: msg.isMine
                                                      ? const Color(0xFF6B7C93)
                                                      : Colors.grey.shade600,
                                                  fontWeight: FontWeight.w400,
                                                ),
                                              ),
                                              if (msg.isMine) ...[
                                                const SizedBox(width: 4),
                                                Icon(
                                                  Icons.done_all,
                                                  size: 16,
                                                  color: const Color(0xFF4FC3F7), // Голубые галочки для прочитанных
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Хвостик пузыря (Telegram-стиль)
                                    if (!isNextSameSender)
                                      Positioned(
                                        bottom: 0,
                                        left: msg.isMine ? null : -7,
                                        right: msg.isMine ? -7 : null,
                                        child: CustomPaint(
                                          size: const Size(7, 13),
                                          painter: _BubbleTailPainter(
                                            color: bubbleColor,
                                            isRight: msg.isMine,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                          ),
                        );
                      },
                    ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Поле ввода с анимацией
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _inputScaleAnimation,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _inputScaleAnimation.value,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Focus(
                                onKeyEvent: (node, event) {
                                  if (event is KeyDownEvent) {
                                    // Проверяем, нажат ли Enter
                                    if (event.logicalKey == LogicalKeyboardKey.enter) {
                                      // Проверяем, нажат ли Ctrl (или Meta на Mac)
                                      final isCtrlPressed = HardwareKeyboard.instance.isControlPressed || 
                                                             HardwareKeyboard.instance.isMetaPressed;
                                      if (!isCtrlPressed) {
                                        // Enter без Ctrl - отправляем сообщение
                                        _send();
                                        return KeyEventResult.handled;
                                      }
                                      // Если Ctrl+Enter - ничего не делаем, позволяем новой строке
                                    }
                                  }
                                  return KeyEventResult.ignored;
                                },
                                child: TextField(
                                  controller: _messageController,
                                  focusNode: _messageFocusNode,
                                  minLines: 1,
                                  maxLines: 4,
                                  textInputAction: TextInputAction.newline,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    color: Color(0xFF1A1A1A),
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Сообщение',
                                    hintStyle: TextStyle(
                                      color: Colors.grey.shade500,
                                      fontSize: 15.5,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    border: InputBorder.none,
                                    suffixIcon: AnimatedBuilder(
                                    animation: _sendButtonAnimationController,
                                    builder: (context, child) {
                                      final hasText = _messageController.text.trim().isNotEmpty;
                                      return Padding(
                                        padding: const EdgeInsets.only(right: 12),
                                        child: SizedBox(
                                          width: hasText ? 70 : 40,
                                          height: 40,
                                          child: Stack(
                                            alignment: Alignment.centerRight,
                                            clipBehavior: Clip.none,
                                            children: [
                                              // Иконка смайла
                                              AnimatedPositioned(
                                                duration: const Duration(milliseconds: 300),
                                                curve: Curves.easeInOut,
                                                right: hasText ? 44 : 0,
                                                child: Material(
                                                  color: Colors.transparent,
                                                  child: InkWell(
                                                    onTap: () {
                                                      // TODO: Открыть панель эмодзи
                                                    },
                                                    borderRadius: BorderRadius.circular(14),
                                                    child: Container(
                                                      width: 26,
                                                      height: 26,
                                                      decoration: BoxDecoration(
                                                        color: Colors.transparent,
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                          color: Colors.grey.shade500,
                                                          width: 1.5,
                                                        ),
                                                      ),
                                                      child: Icon(
                                                        Icons.mood_outlined,
                                                        color: Colors.grey.shade700,
                                                        size: 16,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              // Кнопка отправки с анимацией выезжания слева
                                              if (hasText || _sendButtonFadeAnimation.value > 0.0)
                                                Positioned(
                                                  right: 0,
                                                  child: FadeTransition(
                                                    opacity: _sendButtonFadeAnimation,
                                                    child: Transform.translate(
                                                      offset: Offset(_sendButtonSlideAnimation.value, 0),
                                                      child: Material(
                                                        color: Colors.transparent,
                                                        child: InkWell(
                                                          onTap: _send,
                                                          borderRadius: BorderRadius.circular(20),
                                                          child: Container(
                                                            width: 36,
                                                            height: 36,
                                                            decoration: BoxDecoration(
                                                              color: const Color(0xFF0088CC),
                                                              shape: BoxShape.circle,
                                                            ),
                                                            child: const Icon(
                                                              Icons.send_rounded,
                                                              color: Colors.white,
                                                              size: 18,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message {
  final String text;
  final bool isMine;
  final bool isFromBot;
  final String timestamp;

  _Message({
    required this.text,
    required this.isMine,
    this.isFromBot = false,
    required this.timestamp,
  });
}

// Кастомный painter для хвостика пузыря (Telegram-стиль)
class _BubbleTailPainter extends CustomPainter {
  final Color color;
  final bool isRight;

  _BubbleTailPainter({required this.color, required this.isRight});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();
    if (isRight) {
      // Хвостик справа (для своих сообщений) - треугольник направленный вправо
      path.moveTo(0, size.height);
      path.lineTo(size.width * 0.3, size.height * 0.7);
      path.lineTo(size.width * 0.3, size.height * 0.3);
      path.lineTo(0, 0);
      path.close();
    } else {
      // Хвостик слева (для чужих сообщений) - треугольник направленный влево
      path.moveTo(size.width, size.height);
      path.lineTo(size.width * 0.7, size.height * 0.7);
      path.lineTo(size.width * 0.7, size.height * 0.3);
      path.lineTo(size.width, 0);
      path.close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
