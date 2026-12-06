// 首页线条风格，与现有图标图库共用图标名称。
const lineCategoryPaths = <String, String>{
  'hamburger': 'M5 4v4a3 3 0 0 0 6 0V4 M8 4v16 M18 4c-2 2-3 5-3 8h3v8 M18 4v8',
  'bus':
      'M5.5 16.5m-3 0a3 3 0 1 0 6 0a3 3 0 1 0-6 0 M18.5 16.5m-3 0a3 3 0 1 0 6 0a3 3 0 1 0-6 0 M5.5 16.5l4-7h5l-3 7h-6 M18.5 16.5l-4-10h2 M8.5 9.5h2',
  'shopping-bags': 'M4 5h2l2 10h10l2-7H7 M10 19h.1 M17 19h.1',
  'shopping-cart': 'M4 5h2l2 10h10l2-7H7 M10 19h.1 M17 19h.1',
  'video-game':
      'M7 8h10c2 0 3 2 3.5 4l.5 3c.2 2-1.3 3-2.8 2l-3-2h-6.4l-3 2c-1.5 1-3 0-2.8-2l.5-3C4 10 5 8 7 8Z M7 10v4 M5 12h4 M15.5 11h.1 M18 13h.1',
  'house': 'M3 11l9-7 9 7 M6 10v10h12V10 M10 20v-6h4v6',
  'mobile-phone':
      'M8 3h8a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Z M11 17h2',
  'hospital': 'M5 20V4h14v16H5Z M9 20v-4h6v4 M12 7v5 M9.5 9.5h5',
  'graduation-cap': 'M3 9l9-4 9 4-9 4-9-4Z M7 11v4c2 3 8 3 10 0v-4 M21 9v6',
  'wrapped-gift':
      'M5 11v9h14v-9 M4 8h16v3H4Z M12 8v12 M12 8c-7 0-5-6-2-4l2 4c7 0 5-6 2-4l-2 4Z',
  'cat':
      'M5 11V5l4 3h6l4-3v6a6 6 0 0 1-1 7c-3 3-9 3-12 0a6 6 0 0 1-1-7Z M9 13h.1 M15 13h.1 M11 16l1 1 1-1',
  'red-question-mark': 'M5 12h.1 M12 12h.1 M19 12h.1',
  'money-bag': 'M12 4v11 M8 11l4 4 4-4 M5 16v3h14v-3',
  'trophy':
      'M8 4h8v5a4 4 0 0 1-8 0V4Z M8 6H4v2a3 3 0 0 0 4 3 M16 6h4v2a3 3 0 0 1-4 3 M12 13v5 M8 19h8',
  'chart-increasing': 'M4 19h16 M6 15l4-4 3 2 5-6 M15 7h3v3',
  'red-envelope': 'M6 4h12v16H6Z M6 7l6 4 6-4 M12 11v4',
  'briefcase': 'M8 7V4h8v3 M4 7h16v12H4Z M4 12h16 M10 12v2h4v-2',
  'plus': 'M5 12h14 M12 5v14',
  'left-right-arrow': 'M4 8h15l-3-3 M20 16H5l3 3',
  'credit-card': 'M4 5h16v14H4Z M4 9h16 M7 15h4',
  'atm-sign': 'M4 4h16v16H4Z M7 7h10v4H7Z M8 15h8 M10 17h4',
  'bar-chart': 'M4 19.5h16 M7 16v-4 M12 16V8 M17 16V4',
  'receipt': 'M6 4h12v16l-3-2-3 2-3-2-3 2Z M9 8h6 M9 12h6',
  'calendar':
      'M6 5h12a2 2 0 0 1 2 2v12H4V7a2 2 0 0 1 2-2Z M4 10h16 M8 4v3 M16 4v3 M8 14h1 M12 14h1 M16 14h1',
  'pig-face':
      'M5 11l-1-5 5 2a8 8 0 0 1 6 0l5-2-1 5a6 6 0 0 1-1 7c-3 3-9 3-12 0a6 6 0 0 1-1-7Z M9 12h.1 M15 12h.1 M9 16c0-2 6-2 6 0s-6 2-6 0Z',
  'books':
      'M6 4h12v16H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z M4 17h14 M8 8h6 M8 11h4',
  'magnifying-glass-tilted-left':
      'M10 4a6 6 0 1 0 0 12a6 6 0 0 0 0-12Z M14.5 14.5l5 5',
  'memo': 'M5 4h14v12l-4 4H5Z M9 8h6 M9 12h6 M15 20v-4h4',
  'gear':
      'M4 7h5m4 0h7 M4 12h10m4 0h2 M4 17h2m4 0h10 M11 5a2 2 0 1 0 0 4a2 2 0 1 0 0-4Z M16 10a2 2 0 1 0 0 4a2 2 0 1 0 0-4Z M8 15a2 2 0 1 0 0 4a2 2 0 1 0 0-4Z',
  'coin': 'M12 4a8 8 0 1 0 0 16a8 8 0 0 0 0-16Z M9 8l3 4 3-4 M12 12v5 M9 14h6',
  'gem-stone': 'M7 5h10l4 5-9 10-9-10 4-5Z M3 10h18 M10 5l-2 5 4 10 4-10-2-5',
};
