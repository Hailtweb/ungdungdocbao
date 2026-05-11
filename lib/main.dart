import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart'; 
import 'dart:convert';

// BIẾN TOÀN CỤC ĐỂ QUẢN LÝ GIAO DIỆN SÁNG/TỐI (DARK MODE)
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.light);

void main() {
  runApp(const VnExpressApp());
}

class VnExpressApp extends StatelessWidget {
  const VnExpressApp({super.key});

  @override
  Widget build(BuildContext context) {
    // ValueListenableBuilder giúp toàn bộ app lắng nghe khi nút Dark Mode bị gạt
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, ThemeMode currentMode, __) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Đọc Báo Online',
          // Theme Sáng
          theme: ThemeData(
            primarySwatch: Colors.blue,
            scaffoldBackgroundColor: Colors.grey[100],
            appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Colors.black87),
            cardColor: Colors.white,
          ),
          // Theme Tối
          darkTheme: ThemeData.dark().copyWith(
            scaffoldBackgroundColor: Colors.grey[900],
            appBarTheme: AppBarTheme(backgroundColor: Colors.grey[850], foregroundColor: Colors.white),
            cardColor: Colors.grey[800],
          ),
          themeMode: currentMode, // Áp dụng theme theo biến toàn cục
          home: const MainScreen(),
        );
      },
    );
  }
}

// ==========================================
// 1. DATA MODEL
// ==========================================
class Article {
  final String title;
  final String link;
  final String imageUrl;
  final String description;
  final String pubDate;

  Article({required this.title, required this.link, required this.imageUrl, required this.description, required this.pubDate});
}

// ==========================================
// 2. MÀN HÌNH CHÍNH & BOTTOM NAVIGATION BAR
// ==========================================
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  final GlobalKey<RssListScreenState> _homeKey = GlobalKey();
  late List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _screens = [
      RssListScreen(
        key: _homeKey, 
        title: "Tin tổng hợp", 
        rssUrl: "https://vnexpress.net/rss/tin-noi-bat.rss"
      ),
      const CategoryScreen(), // Màn hình Chủ đề
      const RssListScreen(
        title: "Tin mới nhất", 
        rssUrl: "https://vnexpress.net/rss/tin-moi-nhat.rss",
        itemLimit: 10, // GIỚI HẠN HIỂN THỊ 10 TIN NHƯ YÊU CẦU
      ),
      const SettingsScreen(), // Màn hình Cài đặt
    ];
  }

  void _onItemTapped(int index) {
    if (_selectedIndex == index) {
      if (index == 0) _homeKey.currentState?.scrollToTop();
    } else {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _screens),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.blue[800],
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.article), label: "Tin tổng hợp"),
          BottomNavigationBarItem(icon: Icon(Icons.category_outlined), label: "Chủ đề"),
          BottomNavigationBarItem(icon: Icon(Icons.trending_up), label: "Tin mới nhất"),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: "Cài đặt"),
        ],
      ),
    );
  }
}

// ==========================================
// 3. MÀN HÌNH ĐỌC RSS 
// ==========================================
class RssListScreen extends StatefulWidget {
  final String title;
  final String rssUrl;
  final int? itemLimit; // Biến giới hạn số lượng tin

  const RssListScreen({super.key, required this.title, required this.rssUrl, this.itemLimit});

  @override
  State<RssListScreen> createState() => RssListScreenState();
}

class RssListScreenState extends State<RssListScreen> with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();
  List<Article> _articles = [];
  bool _isLoading = true;

  @override
  bool get wantKeepAlive => true; 

  @override
  void initState() {
    super.initState();
    _fetchRss(); 
  }

  void scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    }
  }

  Future<void> _fetchRss() async {
    try {
      final response = await http.get(Uri.parse(widget.rssUrl));
      if (response.statusCode == 200) {
        
        // 1. Lấy chuỗi dữ liệu thô từ VnExpress
        String rawXml = utf8.decode(response.bodyBytes);

        // 2. GIẢI PHÁP BÀN TAY SẮT: Không dùng thư viện XML nữa, dùng Regex tự quét!
        List<Article> parsedArticles = [];

        // Tìm tất cả các khối <item> ... </item> chứa bài báo
        final itemRegex = RegExp(r'<item>(.*?)</item>', dotAll: true);
        final items = itemRegex.allMatches(rawXml);

        for (var match in items) {
          // Lấy nội dung thô của từng bài báo
          String itemStr = match.group(1) ?? '';

          // Hàm thợ săn: Móc nội dung nằm giữa 2 thẻ bất kỳ
          String extractTag(String tag) {
            final reg = RegExp('<$tag>(.*?)</$tag>', dotAll: true);
            String content = reg.firstMatch(itemStr)?.group(1) ?? '';
            // Xóa cái vỏ <![CDATA[ ... ]]> nếu có
            return content.replaceAll('<![CDATA[', '').replaceAll(']]>', '').trim();
          }

          // Gọi thợ săn đi lấy dữ liệu
          final title = extractTag('title');
          final link = extractTag('link');
          final pubDate = extractTag('pubDate');
          final rawDescription = extractTag('description');

          // Móc link ảnh (.jpg, .png) từ trong mô tả
          final imgRegex = RegExp(r'<img[^>]+src="([^">]+)"');
          final imgMatch = imgRegex.firstMatch(rawDescription);
          final imageUrl = imgMatch != null ? imgMatch.group(1) ?? '' : 'https://placehold.co/100x100?text=No+Image';

          // Dọn sạch rác HTML để lấy chữ thuần túy làm tóm tắt
          final cleanDesc = rawDescription.replaceAll(RegExp(r'<[^>]*>'), '').trim();

          // Lắp ráp thành bài báo hoàn chỉnh
          parsedArticles.add(Article(
            title: title, 
            link: link, 
            imageUrl: imageUrl, 
            description: cleanDesc, 
            pubDate: pubDate
          ));
        }

        // Cắt danh sách nếu có yêu cầu itemLimit (cho tab Tin mới nhất)
        if (widget.itemLimit != null && parsedArticles.length > widget.itemLimit!) {
          parsedArticles = parsedArticles.take(widget.itemLimit!).toList();
        }

        setState(() {
          _articles = parsedArticles;
          _isLoading = false;
        });
      }
    } catch (e) {
      print("Lỗi đọc RSS: $e");
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); 
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold)),
        elevation: 1,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _isLoading = true);
              _fetchRss(); 
            },
          )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: _articles.length,
              itemBuilder: (context, index) {
                final article = _articles[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    title: Text(article.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(article.pubDate, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ),
                    trailing: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(article.imageUrl, width: 80, height: 80, fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(width: 80, height: 80, color: Colors.grey, child: const Icon(Icons.broken_image, color: Colors.white)),
                      ),
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ArticleDetailScreen(
                            title: article.title,
                            link: article.link,
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}

// ==========================================
// 4. MÀN HÌNH CHỦ ĐỀ
// ==========================================
class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key});

  final Map<String, String> categories = const {
    "Thế giới": "https://vnexpress.net/rss/the-gioi.rss",
    "Kinh doanh": "https://vnexpress.net/rss/kinh-doanh.rss",
    "Giải trí": "https://vnexpress.net/rss/giai-tri.rss",
    "Thể thao": "https://vnexpress.net/rss/the-thao.rss",
    "Pháp luật": "https://vnexpress.net/rss/phap-luat.rss",
    "Giáo dục": "https://vnexpress.net/rss/giao-duc.rss",
  };

  @override
  Widget build(BuildContext context) {
    final keys = categories.keys.toList();
    return Scaffold(
      appBar: AppBar(title: const Text("Chủ đề", style: TextStyle(fontWeight: FontWeight.bold)), centerTitle: true, elevation: 1),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, // 2 cột
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 1.5,
        ),
        itemCount: keys.length,
        itemBuilder: (context, index) {
          final title = keys[index];
          final link = categories[title]!;
          return InkWell(
            onTap: () {
              // Bấm vào chủ đề sẽ đẩy sang trang list RSS mới
              Navigator.push(context, MaterialPageRoute(builder: (context) => RssListScreen(title: title, rssUrl: link)));
            },
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              child: Center(
                child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ==========================================
// 5. MÀN HÌNH CÀI ĐẶT
// ==========================================
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Cài đặt", style: TextStyle(fontWeight: FontWeight.bold)), centerTitle: true, elevation: 1),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // NÚT CHUYỂN ĐỔI DARK MODE / LIGHT MODE
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: themeNotifier,
              builder: (_, ThemeMode currentMode, __) {
                return SwitchListTile(
                  title: const Text("Chế độ tối (Dark Mode)", style: TextStyle(fontWeight: FontWeight.bold)),
                  secondary: Icon(currentMode == ThemeMode.dark ? Icons.dark_mode : Icons.light_mode),
                  value: currentMode == ThemeMode.dark,
                  onChanged: (bool isDark) {
                    themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          const Text("THÔNG TIN SINH VIÊN", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(height: 10),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            child: const Column(
              children: [
                ListTile(leading: Icon(Icons.person), title: Text("Họ và tên"), subtitle: Text("Nguyễn Trung Hải")),
                Divider(height: 1),
                ListTile(leading: Icon(Icons.badge), title: Text("MSSV"), subtitle: Text("2224802010805")),
                Divider(height: 1),
                ListTile(leading: Icon(Icons.class_), title: Text("Lớp"), subtitle: Text("D22CNTT02")), 
              ],
            ),
          )
        ],
      ),
    );
  }
}
// ==========================================
// 6. MÀN HÌNH ĐỌC BÁO BÊN TRONG APP (WEBVIEW)
// ==========================================

class ArticleDetailScreen extends StatefulWidget {
  final String title;
  final String link;

  const ArticleDetailScreen({super.key, required this.title, required this.link});

  @override
  State<ArticleDetailScreen> createState() => _ArticleDetailScreenState();
}

class _ArticleDetailScreenState extends State<ArticleDetailScreen> {
  late final WebViewController _controller;
  bool _isLoading = true; // Thêm biến xoay vòng chờ tải web

  @override
  void initState() {
    super.initState();
    // Cấu hình lõi duyệt web
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted) // Cho phép chạy Javascript để load ảnh/video
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) {
            setState(() {
              _isLoading = false; // Tải xong web thì tắt vòng xoay
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.link));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
        elevation: 1,
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading)
            const Center(
              child: CircularProgressIndicator(), // Vòng xoay chờ tải
            ),
        ],
      ),
    );
  }
}