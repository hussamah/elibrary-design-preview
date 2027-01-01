import 'app_state.dart';

class S {
  S(this.ar);
  final bool ar;

  factory S.of(AppState s) => S(s.isAr);

  String get home => ar ? 'الرئيسية' : 'Home';
  String get library => ar ? 'المكتبة' : 'Library';
  String get add => ar ? 'إضافة' : 'Add';
  String get stats => ar ? 'الإحصائيات' : 'Stats';
  String get more => ar ? 'المزيد' : 'More';

  String get myLibrary => ar ? 'مكتبتي' : 'My Library';
  String booksCount(int n) {
    if (!ar) return n == 1 ? '1 book' : '$n books';
    if (n == 1) return 'كتاب واحد';
    if (n == 2) return 'كتابان';
    final mod = n % 100;
    if (mod >= 3 && mod <= 10) return '$n كتب';
    if (mod >= 11) return '$n كتاباً';
    return '$n كتاب';
  }

  String get all => ar ? 'الكل' : 'All';
  String get readingNow => ar ? 'أقرأ حالياً' : 'Reading';
  String get upNext => ar ? 'التالي' : 'Up Next';
  String get finished => ar ? 'المنتهية' : 'Finished';

  String get search => ar ? 'بحث' : 'Search';
  String get searchHint => ar ? 'ابحث في مكتبتك...' : 'Search your library...';
  String get noResults => ar ? 'ماكو كتب هنا' : 'No books here';

  String get changeCover => ar ? 'تغيير الغلاف' : 'Change cover';
  String get changeCoverSub => ar
      ? 'اختار صورة غلاف من جهازك أو من النماذج'
      : 'Pick a cover from your device or samples';
  String get fromDevice => ar ? 'من الجهاز' : 'From device';
  String get sampleCovers => ar ? 'أغلفة نموذجية' : 'Sample covers';
  String get openBook => ar ? 'فتح الكتاب' : 'Open book';
  String get done => ar ? 'تم' : 'Done';
  String get cancel => ar ? 'إلغاء' : 'Cancel';

  String get addBook => ar ? 'إضافة كتاب' : 'Add a book';
  String get previewBadge => ar ? 'نموذج تصميم' : 'Design preview';

  // Reader
  String get contents => ar ? 'الفهرس' : 'Contents';
  String get display => ar ? 'العرض' : 'Display';
  String get editText => ar ? 'تعديل النص' : 'Edit text';
  String get bookmark => ar ? 'إشارة مرجعية' : 'Bookmark';
  String get chapter => ar
      ? 'الفصل الأول · النزول في جحر الأرنب'
      : 'Chapter One · Down the Rabbit-Hole';
  String get chapterShort => ar ? 'الفصل الأول' : 'Chapter One';

  String get readingTheme => ar ? 'خلفية القراءة' : 'Reading background';
  String get white => ar ? 'أبيض' : 'White';
  String get sepia => ar ? 'بني' : 'Sepia';
  String get black => ar ? 'أسود' : 'Black';
  String get highlightColor => ar ? 'لون التظليل' : 'Highlight colour';
  String get fontSize => ar ? 'حجم الخط' : 'Font size';
  String get speed => ar ? 'السرعة' : 'Speed';

  String get startAudio => ar ? 'تشغيل الصوت' : 'Start audio';
  String get stopAudio => ar ? 'إيقاف الصوت' : 'Stop audio';

  String get listenOnly => ar ? 'استماع فقط' : 'Listen only';
  String get sleepTimer => ar ? 'مؤقت النوم' : 'Sleep timer';
  String get repeatSentence => ar ? 'تكرار الجملة' : 'Repeat sentence';

  // Edit toolbar
  String get title => ar ? 'عنوان' : 'Title';
  String get subtitle => ar ? 'عنوان فرعي' : 'Subtitle';
  String get content => ar ? 'محتوى' : 'Content';
  String get small => ar ? 'صغير' : 'Small';
  String get addAudio => ar ? 'إضافة صوت' : 'Add audio';
  String get addPicture => ar ? 'إضافة صورة' : 'Add picture';
  String get addTask => ar ? 'إضافة مهمة' : 'Add task';
  String get selectHint => ar
      ? 'اضغط على كلمة وحدد النص ثم اختر التنسيق'
      : 'Tap a word, extend the selection, then format';
  String get editDone => ar ? 'إنهاء التعديل' : 'Finish editing';
  String get mockNote => ar
      ? 'هذا نموذج تصميم، الزر للعرض فقط'
      : 'Design mockup: this button is for display only';

  // Other tabs
  String get homeGreeting => ar ? 'أهلاً حسام' : 'Hello Hussam';
  String get continueReading => ar ? 'كمّل القراءة' : 'Continue reading';
  String get dailyGoal => ar ? 'هدف اليوم' : 'Daily goal';
  String get minutes => ar ? 'دقيقة' : 'min';
  String get comingSoon => ar
      ? 'هاي الشاشة راح تنبني بالمراحل الجاية'
      : 'This screen will be built in the next phases';
  String get language => ar ? 'لغة الواجهة' : 'Interface language';
  String get vocab => ar ? 'دفتر المفردات' : 'Vocabulary notebook';
  String get shelves => ar ? 'الرفوف والمجموعات' : 'Shelves & collections';
  String get settings => ar ? 'الإعدادات' : 'Settings';
  String get offline => ar ? 'التنزيلات' : 'Downloads';
}
