# -*- coding: utf-8 -*-
# TagNava — Copyright (C) 2026 Matin Zahedi
# Licensed under the GNU General Public License v3.0; see LICENSE.
"""TagNava — رابط گرافیکی دسکتاپ (PySide6).

اجرا: python gui.py
ساخت فایل اجرایی بدون پنجره‌ی فرمان:
  python -m PyInstaller --onefile --windowed --name TagNava --icon icon.ico --add-data "fonts;fonts" --add-data "icon.png;." gui.py

فونت رابط «وزیرمتن» است و از پوشه‌ی fonts بارگذاری می‌شود
(لایسنس SIL OFL 1.1 — فایل fonts/OFL.txt).

منطق شناسایی و اعمال از engine.py می‌آید و دست‌نخورده است.
طراحی (نسخه‌ی تأییدشده‌ی preview3): پس‌زمینه‌ی aurora شرابی/طلایی روی
زغال، سایدبار چسبیده به لبه + صفحه‌ی وینیل، کارت‌های تیره‌ی ملایم و
قرص‌های وضعیت کپسولی. کاشی کنار هر آهنگ کاور خود آهنگ را نشان می‌دهد
(پیشنهاد رسمی، بعد کاور داخل فایل، وگرنه حرف اول اسم).
"""
import hashlib
import json
import math
import os
import shutil
import subprocess
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

from PySide6.QtCore import (QEasingCurve, QObject, QPoint, QPointF,
                            QPropertyAnimation, Property, QRect, QRectF, QSettings, QSize,
                            Qt, QThread, QTimer, QUrl, Signal)
from PySide6.QtGui import (QBrush, QColor, QDesktopServices, QFont,
                           QFontDatabase, QFontMetrics,
                           QIcon, QImage, QLinearGradient, QPainter, QPainterPath,
                           QPen, QPixmap, QRadialGradient)
from PySide6.QtWidgets import (
    QApplication, QCheckBox, QComboBox, QDialog, QFileDialog, QFrame,
    QGraphicsOpacityEffect, QHBoxLayout, QLayout,
    QHeaderView, QLabel, QLineEdit, QListWidget, QListWidgetItem,
    QMainWindow, QMessageBox, QProgressBar,
    QPushButton, QScrollArea, QSizePolicy, QStackedWidget, QTableWidget,
    QTableWidgetItem,
    QVBoxLayout, QWidget,
)

import engine

try:
    from shiboken6 import isValid as _qt_is_valid
except Exception:  # pragma: no cover
    def _qt_is_valid(obj):
        return obj is not None


def _worker_running(worker):
    """True only for a live QThread; a deleteLater-ed worker's Python
    wrapper survives but touching it raises RuntimeError."""
    try:
        return worker is not None and _qt_is_valid(worker) \
            and worker.isRunning()
    except RuntimeError:
        return False

BASE = Path(__file__).resolve().parent


class FlowLayout(QLayout):
    """چیدمان جریانی: چیپ‌ها در عرض کم به ردیف بعد می‌روند و بریده نمی‌شوند."""

    def __init__(self, parent=None, spacing=8):
        super().__init__(parent)
        self._items = []
        self._spacing = spacing
        self.setContentsMargins(0, 0, 0, 0)

    def addItem(self, item):
        self._items.append(item)

    def count(self):
        return len(self._items)

    def itemAt(self, index):
        return self._items[index] if 0 <= index < len(self._items) else None

    def takeAt(self, index):
        return self._items.pop(index) if 0 <= index < len(self._items) else None

    def expandingDirections(self):
        return Qt.Orientations(0)

    def hasHeightForWidth(self):
        return True

    def heightForWidth(self, width):
        return self._do_layout(QRect(0, 0, width, 0), test=True)

    def setGeometry(self, rect):
        super().setGeometry(rect)
        self._do_layout(rect, test=False)

    def sizeHint(self):
        w = self.geometry().width()
        if w <= 0 and self.parentWidget() is not None:
            w = self.parentWidget().width()
        return QSize(0, self.heightForWidth(w) if w > 0 else 40)

    def minimumSize(self):
        size = QSize()
        for item in self._items:
            size = size.expandedTo(item.minimumSize())
        m = self.contentsMargins()
        return size + QSize(m.left() + m.right(), m.top() + m.bottom())

    def _do_layout(self, rect, test):
        rtl = self.parentWidget() is not None and \
            self.parentWidget().layoutDirection() == Qt.RightToLeft
        x = rect.right() if rtl else rect.left()
        y = rect.top()
        line_h = 0
        for item in self._items:
            w = item.sizeHint().width()
            h = item.sizeHint().height()
            if rtl:
                if x - w < rect.left() and line_h:
                    x = rect.right()
                    y += line_h + self._spacing
                    line_h = 0
                if not test:
                    item.setGeometry(QRect(x - w, y, w, h))
                x -= w + self._spacing
            else:
                if x + w > rect.right() and line_h:
                    x = rect.left()
                    y += line_h + self._spacing
                    line_h = 0
                if not test:
                    item.setGeometry(QRect(x, y, w, h))
                x += w + self._spacing
            line_h = max(line_h, h)
        return y + line_h - rect.top()


class ElidedLabel(QLabel):
    """برچسب تک‌خطی با … وقتی جا کم است؛ متن کامل در تول‌تیپ می‌ماند."""

    def __init__(self, text, parent=None):
        super().__init__(text, parent)
        self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Preferred)
        self._full = text
        self.setToolTip(text)
        self.setMinimumWidth(40)
        self.setLayoutDirection(Qt.LeftToRight)

    def paintEvent(self, event):
        painter = QPainter(self)
        painter.setLayoutDirection(Qt.LeftToRight)
        metrics = QFontMetrics(self.font())
        elided = metrics.elidedText(self._full, Qt.ElideRight, self.width())
        painter.setPen(QColor(text_color()))
        painter.drawText(self.rect(), Qt.AlignLeft | Qt.AlignVCenter, elided)



def resource_dir():
    """پوشه‌ی منابع: کنار فایل در حالت عادی، _MEIPASS در نسخه‌ی PyInstaller."""
    meipass = getattr(sys, "_MEIPASS", None)
    return Path(meipass) if meipass else BASE


def app_icon():
    """آیکن برنامه از منابع باندل‌شده؛ نبودنش برنامه را نمی‌شکند.

    --icon در PyInstaller فقط آیکن فایل exe را می‌گذارد؛ آیکن پنجره و
    تسک‌بار ویندوز از همین QIcon در زمان اجرا می‌آید، پس icon.png باید
    با --add-data داخل exe جا بگیرد.
    """
    icon_path = resource_dir() / "icon.png"
    if icon_path.exists():
        icon = QIcon(str(icon_path))
        if not icon.isNull():
            return icon
    return None


def set_windows_app_id():
    """AppUserModelID صریح تا تسک‌بار ویندوز آیکن و گروه‌بندی درست بدهد."""
    if sys.platform != "win32":
        return
    try:
        import ctypes
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID(
            "iGhermezi.TagNava")
    except Exception:
        pass


FONT_FAMILY = "Vazirmatn"


def load_fonts():
    """فونت وزیرمتن را از پوشه‌ی fonts ثبت می‌کند؛ نبودنش برنامه را نمی‌شکند."""
    fonts_dir = resource_dir() / "fonts"
    loaded = []
    if fonts_dir.is_dir():
        for path in sorted(fonts_dir.glob("Vazirmatn-*.ttf")):
            font_id = QFontDatabase.addApplicationFont(str(path))
            if font_id != -1:
                loaded.extend(QFontDatabase.applicationFontFamilies(font_id))
    return FONT_FAMILY if FONT_FAMILY in loaded else None


LABELS = {"certain": "قطعی", "uncertain": "نامطمئن", "cleaned": "تمیزکردن تگ",
          "done": "درست‌شده", "unknown": "ناشناخته", "mix-skip": "ریمیکس/میکس"}
# رنگ‌های ملایم و هماهنگ با تم شرابی/طلایی: زمردی، کهربایی، آسمانی، رزی، خاکستری
STATUS_COLORS = {"certain": "#3ecf8e", "uncertain": "#f0b35e",
                 "cleaned": "#6cb2f5", "unknown": "#fb7a93",
                 "done": "#2dd4bf", "mix-skip": "#a39e98",
                 "duplicate": "#c084fc"}
PILL_LABELS = {**LABELS, "duplicate": "تکراری"}

# پالت: زغال عمیق + شرابی + طلایی
INK = "#0c090b"
ORANGE = "#ff7a1a"      # نارنجی ساندکلاد؛ با طلایی گرادیان می‌سازد
ORANGE_GOLD = "#f59e2e"
PANEL = "rgba(255,255,255,0.07)"
LINE = "rgba(255,255,255,0.16)"
GOLD = "#e8b34b"
CREAM = "#f7ead2"
MUTED = "#b8a6a0"
APP_VERSION = "1.5.0"
REPO_URL = "https://github.com/iGhermezi/tagnava"
SUPPORT_EMAIL = "tagnava@muse.ai"
CARD_NUMBER = "6219861992194471"
CARD_DISPLAY = "6219 8619 9219 4471"
CARD_NAME = "متین زاهدی"

STYLE = f"""
QWidget {{ color: #f5efe9;
           font-family: "Vazirmatn", "Segoe UI", Tahoma, sans-serif;
           font-size: 14px; background: transparent; }}
QLabel {{ background: transparent; }}
QLabel#tagline {{ font-size: 13px; }}
QLabel#brand {{ font-size: 32px; font-weight: 800; color: {CREAM};
                letter-spacing: 0.5px; }}
QLabel#tagline {{ font-size: 13px; }}
QLabel#brandSub {{ color: {MUTED}; font-size: 12.5px; }}
QLabel#navHead {{ color: #8a7670; font-size: 11px; font-weight: bold; }}
QLabel#navItem {{ color: #cbb8b0; font-size: 14px; font-weight: 600;
                  padding: 9px 16px;
                  border-radius: 21px; background: transparent; }}
QLabel#navItemActive {{ color: {CREAM}; font-size: 14px; font-weight: bold;
    padding: 9px 16px; border-radius: 21px;
    background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 rgba(150,36,54,0.92), stop:0.72 rgba(122,31,43,0.92),
        stop:1 rgba(255,122,26,0.75));
    border: 1px solid rgba(255,205,150,0.28); }}
QLabel#statNum {{ font-size: 28px; font-weight: 800; }}
QLabel#statLab {{ color: {MUTED}; font-size: 12px; font-weight: 600; }}
QLabel#heroTitle {{ font-size: 38px; font-weight: 800; color: #fff7e8; }}
QLabel#heroSub {{ color: #c9ada2; font-size: 13.5px; font-weight: 500; }}
QPushButton#githubBtn {{ color: #cbb8b0; font-size: 13.5px; font-weight: 700;
    padding: 9px 16px; border-radius: 21px; background: transparent;
    border: 1px solid rgba(255,255,255,0.10); text-align: right; }}
QPushButton#githubBtn:hover {{ color: {CREAM};
    background: rgba(255,240,215,0.07);
    border-color: rgba(232,179,75,0.55); }}
QLabel#phase {{ color: {MUTED}; font-size: 13px; }}
QFrame#glass {{ background: transparent; border: none; }}
QLineEdit {{ background: rgba(255,255,255,0.065);
             border: 1px solid rgba(255,255,255,0.10);
             border-radius: 21px; padding: 10px 20px; font-size: 14px;
             selection-background-color: #7a1f2b; }}
QLineEdit:focus {{ background: rgba(255,255,255,0.09);
                   border-color: rgba(255,122,26,0.85); }}
QPushButton {{ background: rgba(255,255,255,0.075);
               border: 1px solid rgba(255,255,255,0.09);
               border-radius: 21px;
               padding: 10px 24px; font-size: 14px; font-weight: 700; }}
QPushButton:hover {{ background: rgba(255,240,215,0.14);
                     border-color: rgba(245,158,46,0.65); }}
QPushButton:pressed {{ background: rgba(255,255,255,0.05); }}
QPushButton:disabled {{ color: rgba(200,180,170,0.45);
    background: rgba(255,255,255,0.035);
    border-color: rgba(255,255,255,0.08); }}
QPushButton#primary {{ background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 #ff7a1a, stop:0.55 #f59e2e, stop:1 #e8b34b);
        color: #2a1c04; border: 1px solid rgba(255,240,200,0.45);
        font-weight: 800; }}
QPushButton#primary:hover {{ background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 #ff8f3d, stop:0.55 #ffb03a, stop:1 #f2c96b); }}
QPushButton#primary:disabled {{ background: rgba(232,179,75,0.22);
                                color: rgba(42,28,4,0.55);
                                border-color: rgba(255,240,200,0.25); }}
QProgressBar {{ background: rgba(255,255,255,0.10);
                border: 1px solid rgba(255,255,255,0.14);
                border-radius: 5px; height: 10px; text-align: center;
                color: transparent; font-size: 1px; }}
QProgressBar::chunk {{ border-radius: 5px;
    background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 #7a1f2b, stop:0.45 #ff7a1a, stop:1 {GOLD}); }}
QTableWidget {{ background: transparent; border: none;
                alternate-background-color: rgba(255,255,255,0.025);
                gridline-color: rgba(255,255,255,0.0); }}
QTableWidget::item {{ padding: 6px 12px; border: none;
                      border-bottom: 1px solid rgba(255,255,255,0.06); }}
QTableWidget::item:hover {{ background: rgba(255,240,215,0.06); }}
QHeaderView::section {{ background: transparent; color: #9b857e;
    border: none; border-bottom: 1px solid rgba(255,255,255,0.14);
    padding: 11px 12px; font-size: 11.5px; font-weight: 800; }}
QComboBox {{ background: rgba(255,255,255,0.07);
             border: 1px solid rgba(245,158,46,0.45);
             border-radius: 18px; padding: 7px 14px; font-weight: 600; }}
QComboBox::drop-down {{ border: none; width: 22px; }}
QComboBox QAbstractItemView {{ background: #1d1216; color: #f5efe9;
    border: 1px solid {LINE}; selection-background-color: #7a1f2b;
    outline: none; }}
QCheckBox::indicator {{ width: 20px; height: 20px; border-radius: 7px;
    border: 1.5px solid rgba(255,255,255,0.35);
    background: rgba(0,0,0,0.25); }}
QCheckBox::indicator:hover {{ border-color: {GOLD}; }}
QCheckBox::indicator:checked {{ background: qlineargradient(
        x1:0,y1:0,x2:1,y2:1, stop:0 #ff7a1a, stop:1 {GOLD});
    border-color: rgba(255,240,200,0.6); image: none; }}
QCheckBox::indicator:indeterminate {{ background: qlineargradient(
        x1:0,y1:0,x2:1,y2:0, stop:0 {GOLD}, stop:0.5 {GOLD},
        stop:0.51 rgba(0,0,0,0.25), stop:1 rgba(0,0,0,0.25));
    border-color: {GOLD}; image: none; }}
QCheckBox::indicator:disabled {{ border-color: rgba(255,255,255,0.14);
    background: rgba(0,0,0,0.18); }}
QScrollBar:vertical {{ background: transparent; width: 10px; margin: 4px 2px; }}
QScrollBar::handle:vertical {{ background: rgba(255,255,255,0.16);
    border-radius: 5px; min-height: 40px; }}
QScrollBar::handle:vertical:hover {{ background: rgba(245,158,46,0.65); }}
QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical {{ height: 0; }}
QScrollBar:horizontal {{ background: transparent; height: 10px; }}
QScrollBar::handle:horizontal {{ background: rgba(255,255,255,0.16);
    border-radius: 5px; }}
QScrollBar::add-line:horizontal, QScrollBar::sub-line:horizontal {{ width: 0; }}
QMessageBox {{ background: #1d1216; }}
QDialog {{ background: #1d1216; }}
QLabel#settingsSection {{ color: #f59e2e; font-size: 12.5px; font-weight: 800; }}
QLabel#supportEmail {{ color: #fff7e8; font-size: 16px; font-weight: 700; }}
QLabel#supportCopied {{ color: #3ecf8e; font-size: 13px; font-weight: 700; }}
QToolTip {{ background: #241419; color: #f5efe9;
            border: 1px solid rgba(232,179,75,0.4); padding: 6px 10px;
            border-radius: 8px; }}
QLabel#sumTitle {{ font-size: 18px; font-weight: 800; color: {CREAM}; }}
QLabel#sumBig {{ font-size: 30px; font-weight: 800; color: #f59e2e; }}
QLabel#sumLab {{ color: {MUTED}; font-size: 12px; }}
QLabel#groupTitle {{ font-size: 12.5px; font-weight: 700; color: #fff7e8; }}
QLabel#groupDesc {{ color: {MUTED}; font-size: 11.5px; }}
QFrame#groupCard {{ background: rgba(255,255,255,0.055);
    border: 1px solid rgba(255,255,255,0.07); border-radius: 16px; }}
QFrame#groupCard:hover {{ background: rgba(255,240,215,0.085);
    border-color: rgba(245,158,46,0.40); }}
QScrollArea {{ background: transparent; border: none; }}
QLabel#percent {{ font-size: 62px; font-weight: 800; color: {GOLD}; }}
QLabel#applyTitle {{ font-size: 22px; font-weight: 800; color: #fff7e8; }}
QLabel#applyCounts {{ color: #e6cfc4; font-size: 14px; font-weight: 500; }}
QFrame#currentCard {{ background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 rgba(122,31,43,0.55), stop:1 rgba(255,122,26,0.22));
    border: 1px solid rgba(245,158,46,0.50); border-radius: 20px; }}
QLabel#currentName {{ font-size: 17px; font-weight: 800; color: #fff7e8; }}
QLabel#currentStage {{ color: {GOLD}; font-size: 13.5px; font-weight: 700; }}
QListWidget {{ background: transparent; border: none; outline: none; }}
QListWidget::item {{ border: none; border-radius: 16px; padding: 2px; }}
QListWidget::item:selected {{ background: transparent; }}
QLabel#doneCheck {{ font-size: 44px; font-weight: 800; color: #3ecf8e;
    border: 2px solid rgba(62,207,142,0.55); border-radius: 42px;
    background: rgba(62,207,142,0.10); }}
QLabel#doneTitle {{ font-size: 26px; font-weight: 800; color: #fff7e8; }}
QLabel#doneSub {{ color: #e6cfc4; font-size: 14px; }}
QPushButton#danger {{ border-color: rgba(251,122,147,0.5);
                      color: #fb7a93; }}
QPushButton#drawerRow {{ color: #f5efe9; font-size: 14px; font-weight: 600;
    padding: 12px 4px; border-radius: 14px; background: transparent;
    border: none; text-align: right; }}
QPushButton#drawerRow:hover {{ background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 rgba(150,36,54,0.38), stop:1 rgba(255,122,26,0.16)); }}
QFrame#toggleRow {{ border-radius: 14px; background: transparent; }}
QFrame#toggleRow:hover {{ background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 rgba(150,36,54,0.38), stop:1 rgba(255,122,26,0.16)); }}
QLabel#drawerRowText {{ color: #f5efe9; font-size: 14px; font-weight: 600; }}
QFrame#folderChip {{ background: rgba(255,255,255,0.06);
    border: 1px solid rgba(255,255,255,0.10); border-radius: 18px; }}
QLabel#folderPath {{ color: #e6cfc4; font-size: 12.5px; }}
QPushButton#chipX {{ padding: 2px 10px; border-radius: 11px; font-size: 14px; }}
QLabel#tasteTitle {{ font-size: 30px; font-weight: 800; color: #fff7e8; }}
QLabel#tasteSummary {{ color: #e6cfc4; font-size: 14.5px; font-weight: 500; }}
QLabel#tasteHead {{ font-size: 16px; font-weight: 800; color: #fff7e8; }}
QLabel#tasteRow {{ color: #f5efe9; font-size: 14px; font-weight: 600; }}
QLabel#tastePct {{ color: #f59e2e; font-size: 13px; font-weight: 800; }}
QPushButton#moodChip {{ padding: 9px 22px; border-radius: 21px;
    background: rgba(255,255,255,0.07);
    border: 1px solid rgba(255,255,255,0.08);
    font-size: 14px; font-weight: 700; }}
QPushButton#moodChip:hover {{ background: rgba(255,240,215,0.13);
    border-color: rgba(245,158,46,0.55); }}
QPushButton#moodChip:checked {{ color: #2a1c04; font-weight: 800;
    background: qlineargradient(x1:0,y1:0,x2:1,y2:0,
        stop:0 #ff7a1a, stop:0.55 #f59e2e, stop:1 #e8b34b);
    border: 1px solid rgba(255,240,200,0.5); }}
QFrame#moodRow {{ background: rgba(255,255,255,0.05);
    border: 1px solid rgba(255,255,255,0.06); border-radius: 18px; }}
QFrame#moodRow:hover {{ background: rgba(255,240,215,0.09);
    border-color: rgba(245,158,46,0.55); }}
QLabel#moodSongTitle {{ color: #f5efe9; font-size: 15px;
    font-weight: 800; }}
QLabel#moodSongArtist {{ color: #b8a6a0; font-size: 12.5px; font-weight: 500; }}
QLabel#moodNote {{ color: #e6cfc4; font-size: 13.5px; }}
QPushButton#danger:hover {{ background: rgba(251,122,147,0.12);
                            border-color: rgba(251,122,147,0.8); }}
"""

# تم روشن/تیره؛ پالت روشن هم‌خانواده‌ی اندروید (Pal.lightPal)
LIGHT = False


def text_color():
    return "#2b1a1e" if LIGHT else CREAM


def muted_color():
    return "#7a5c58" if LIGHT else MUTED


def make_style(light):
    """STYLE تیره است؛ روشن با جایگزینی رنگ‌ها از همان ساخته می‌شود."""
    if not light:
        return STYLE
    css = STYLE
    # متن روی دکمه/ناوبری شرابی روشن می‌ماند
    css = css.replace("QLabel#navItemActive { color: #f7ead2;",
                      "QLabel#navItemActive { color: #fff7e8;")
    for dark, lite in [
        ("#fff7e8", "#2b1a1e"), ("#f5efe9", "#2b1a1e"),
        ("#f7ead2", "#7a1f2b"), ("#b8a6a0", "#7a5c58"),
        ("#cbb8b0", "#5c4440"), ("#c9ada2", "#7a5c58"),
        ("#e6cfc4", "#7a5c58"), ("#8a7670", "#9a7a72"),
        ("#9b857e", "#9a7a72"), ("#1d1216", "#f7efe6"),
        ("#241419", "#ffffff"),
        ("rgba(255,240,215,", "rgba(122,31,43,"),
        ("rgba(255,255,255,", "rgba(122,31,43,"),
        ("rgba(0,0,0,0.28)", "rgba(255,255,255,0.75)"),
        ("rgba(0,0,0,0.30)", "rgba(255,255,255,0.75)"),
        ("rgba(0,0,0,0.25)", "rgba(255,255,255,0.70)"),
        ("rgba(0,0,0,0.18)", "rgba(122,31,43,0.08)"),
        ("rgba(200,180,170,0.45)", "rgba(122,92,88,0.55)"),
        ("rgba(122,31,43,0.30)", "rgba(243,217,220,0.65)"),
        ("rgba(122,31,43,0.55)", "rgba(243,217,220,0.85)"),
        ("rgba(150,36,54,0.38)", "rgba(243,217,220,0.80)"),
        ("#f59e2e", "#c96a08"),
    ]:
        css = css.replace(dark, lite)
    # ناوبری فعال شرابی می‌ماند و متنش روشن
    css = css.replace("QLabel#navItemActive { color: #2b1a1e;",
                      "QLabel#navItemActive { color: #fff7e8;")
    return css


_FA_DIGITS = str.maketrans("0123456789", "۰۱۲۳۴۵۶۷۸۹")


def fa_num(n):
    """عدد با رقم فارسی برای نمایش در رابط."""
    return str(n).translate(_FA_DIGITS)


class AnimationClock(QObject):
    """ساعت مشترک همه‌ی انیمیشن‌ها: یک تایمر ۳۰ فریم‌برثانیه برای کل رابط.

    حالت‌ها: idle چرخش آرام وینیل، active تندتر + درخشش (اسکن/اعمال)،
    finished آرام‌آرام می‌ایستد. سرعت با easing عوض می‌شود تا پرش نداشته
    باشد. وقتی پنجره پنهان است MainWindow تایمر را نگه می‌دارد و هر
    ویجت هم قبل از repaint دیده‌شدنش را چک می‌کند.
    """

    tick = Signal()
    IDLE_SPEED = 14.0      # درجه بر ثانیه — یک دور در ~۲۶ ثانیه
    ACTIVE_SPEED = 62.0    # حین اسکن/اعمال
    _instance = None

    def __init__(self):
        super().__init__()
        self.phase = 0.0           # ثانیه‌ی انیمیشن (برای موج و اکولایزر)
        self.vinyl_angle = 0.0     # درجه
        self.vinyl_speed = self.IDLE_SPEED
        self.mode = "idle"
        self.frame = 0
        self._last = time.monotonic()
        self._timer = QTimer(self)
        self._timer.setInterval(33)  # ~۳۰ فریم‌برثانیه؛ برای موج آرام کافی است
        self._timer.timeout.connect(self._advance)

    @classmethod
    def instance(cls):
        if cls._instance is None:
            cls._instance = cls()
        return cls._instance

    def start(self):
        self._last = time.monotonic()
        if not self._timer.isActive():
            self._timer.start()

    def pause(self):
        self._timer.stop()

    def set_mode(self, mode):
        self.mode = mode

    @property
    def _target_speed(self):
        return {"active": self.ACTIVE_SPEED,
                "finished": 0.0}.get(self.mode, self.IDLE_SPEED)

    def _advance(self):
        now = time.monotonic()
        dt = min(now - self._last, 0.1)
        self._last = now
        self.phase += dt
        self.frame += 1
        # نزدیک‌شدن نرم سرعت به هدف (بدون پرش هنگام عوض‌شدن حالت)؛
        # توقف پایان کمی سریع‌تر است تا وینیل معطل نماند
        rate = 2.3 if self.mode == "finished" else 1.6
        self.vinyl_speed += (self._target_speed - self.vinyl_speed) \
            * min(1.0, dt * rate)
        if self.mode == "finished" and self.vinyl_speed < 0.4:
            self.vinyl_speed = 0.0
        self.vinyl_angle = (self.vinyl_angle
                            + self.vinyl_speed * dt) % 360.0
        self.tick.emit()


def fade_in(widget, duration=240):
    """محو‌شدن نرم ویجت هنگام آمدن (تعویض صفحه، پنل خلاصه، کاور)."""
    if widget is None or not widget.isVisible():
        return
    effect = QGraphicsOpacityEffect(widget)
    effect.setOpacity(0.0)
    widget.setGraphicsEffect(effect)
    anim = QPropertyAnimation(effect, b"opacity", widget)
    anim.setDuration(duration)
    anim.setStartValue(0.0)
    anim.setEndValue(1.0)
    anim.setEasingCurve(QEasingCurve.OutCubic)

    def _cleanup():
        if widget.graphicsEffect() is effect:
            widget.setGraphicsEffect(None)

    anim.finished.connect(_cleanup)
    anim.start(QPropertyAnimation.DeleteWhenStopped)


class AuroraWidget(QWidget):
    """پس‌زمینه‌ی aurora + موج‌های حرکتی شرابی/طلایی.

    هاله‌های ثابت یک‌بار در pixmap کش می‌شوند؛ هر فریم فقط چند نوار
    موج سینوسی روی آن کشیده می‌شود تا repaint ارزان بماند. موج‌ها
    یک‌درمیان فریم به‌روز می‌شوند (~۱۵ فریم‌برثانیه برای حرکت آرام کافی
    است) و آلفایشان کم است تا کنتراست متن حفظ شود.
    """

    # (ارتفاع نسبی، دامنه، طول موج نسبی، سرعت فاز، ضخامت، رنگ، آلفا)
    _WAVES = [
        (0.86, 34, 0.85, 0.55, 120, "#9c2438", 48),
        (0.93, 26, 0.62, -0.42, 90, "#e8b34b", 32),
        (0.16, 22, 0.95, 0.38, 100, "#7a1f2b", 38),
        (0.70, 18, 0.55, -0.30, 64, "#c0392b", 24),
    ]

    def __init__(self):
        super().__init__()
        self._base_cache = None
        self._clock = AnimationClock.instance()
        self._clock.tick.connect(self._on_tick)

    def _on_tick(self):
        if self.isVisible() and self._clock.frame % 2 == 0:
            self.update()

    def resizeEvent(self, event):
        self._base_cache = None
        super().resizeEvent(event)

    def _render_base(self):
        """هاله‌های aurora و وینیت — فقط هنگام تغییر اندازه ساخته می‌شود."""
        pix = QPixmap(max(self.width(), 1), max(self.height(), 1))
        p = QPainter(pix)
        p.setRenderHint(QPainter.Antialiasing)
        base = QLinearGradient(0, 0, self.width(), self.height())
        if LIGHT:
            base.setColorAt(0, QColor("#f0dcc8"))
            base.setColorAt(0.5, QColor("#f7efe6"))
            base.setColorAt(1, QColor("#f3d9dc"))
        else:
            base.setColorAt(0, QColor("#180c11"))
            base.setColorAt(0.5, QColor(INK))
            base.setColorAt(1, QColor("#100a0e"))
        p.fillRect(pix.rect(), base)
        w, h = self.width(), self.height()
        glows = [  # (x, y, شعاع, رنگ, آلفا) — ملایم، مثل preview3
            (w * 0.98, -h * 0.18, w * 0.72, "#9c2438", 110),
            (w * 0.72, h * 0.30, w * 0.42, "#7a1f2b", 90),
            (w * 0.08, h * 1.08, w * 0.66, "#5e1220", 105),
            (w * 0.30, h * 0.95, w * 0.40, "#8a5a1e", 55),
            (w * 0.45, -h * 0.30, w * 0.50, "#c0392b", 60),
            (w * 0.12, h * 0.18, w * 0.34, "#e8b34b", 30),
            (w * 0.04, h * 0.92, w * 0.38, "#ff7a1a", 34),
        ]
        for x, y, r, color, alpha in glows:
            if LIGHT:
                alpha = int(alpha * 0.35)
            grad = QRadialGradient(x, y, r)
            c = QColor(color)
            c.setAlpha(alpha)
            grad.setColorAt(0, c)
            mid = QColor(color)
            mid.setAlpha(int(alpha * 0.38))
            grad.setColorAt(0.55, mid)
            c2 = QColor(color)
            c2.setAlpha(0)
            grad.setColorAt(1, c2)
            p.fillRect(pix.rect(), grad)
        # وینیت لبه‌ها برای تمرکز روی محتوا و خوانایی متن
        vig = QRadialGradient(w / 2, h / 2, max(w, h) * 0.78)
        vig.setColorAt(0.62, QColor(0, 0, 0, 0))
        vig.setColorAt(1, QColor(122, 31, 43, 36) if LIGHT
                       else QColor(0, 0, 0, 90))
        p.fillRect(pix.rect(), vig)
        p.end()
        return pix

    def _paint_waves(self, p):
        w, h = self.width(), self.height()
        phase = self._clock.phase
        p.setBrush(Qt.NoBrush)
        for y_rel, amp, wave_rel, speed, thick, color, alpha in self._WAVES:
            path = QPainterPath()
            wavelength = max(w * wave_rel, 120)
            step = 26
            x = -step
            while x <= w + step:
                y = h * y_rel \
                    + math.sin(x / wavelength * math.tau
                               + phase * speed * math.tau * 0.28) * amp \
                    + math.sin(x / (wavelength * 0.37)
                               - phase * speed * 1.7) * amp * 0.32
                if x == -step:
                    path.moveTo(x, y)
                else:
                    path.lineTo(x, y)
                x += step
            # گرادیان افقی شرابی→طلایی روی خود نوار موج
            grad = QLinearGradient(0, 0, w, 0)
            c1 = QColor(color)
            c1.setAlpha(int(alpha * 0.45) if LIGHT else alpha)
            c2 = QColor(GOLD if color != GOLD else "#9c2438")
            c2.setAlpha(max(alpha - 10, 6))
            grad.setColorAt(0, c1)
            grad.setColorAt(0.55, c2)
            grad.setColorAt(1, c1)
            pen = QPen(QBrush(grad), thick)
            pen.setCapStyle(Qt.RoundCap)
            pen.setJoinStyle(Qt.RoundJoin)
            p.setPen(pen)
            p.drawPath(path)

    def paintEvent(self, _event):
        if self._base_cache is None \
                or self._base_cache.size() != self.size():
            self._base_cache = self._render_base()
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        p.drawPixmap(0, 0, self._base_cache)
        self._paint_waves(p)
        p.end()


class PanelFrame(QFrame):
    """کارت تیره‌ی ملایم مثل preview3: پرشدگی شرابی-زغالی نیمه‌شفاف،
    حاشیه‌ی ظریف و گوشه‌ی گرد؛ سایدبار با square=True به لبه می‌چسبد."""

    def __init__(self, radius=20, square=False):
        super().__init__()
        self.radius = 0 if square else radius
        self.square = square
        self.setObjectName("glass")

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        rect = QRectF(0.5, 0.5, self.width() - 1, self.height() - 1)
        path = QPainterPath()
        path.addRoundedRect(rect, self.radius, self.radius)
        body = QLinearGradient(0, 0, 0, self.height())
        if LIGHT:
            body.setColorAt(0, QColor(255, 255, 255, 232))
            body.setColorAt(1, QColor(250, 242, 233, 240))
        else:
            body.setColorAt(0, QColor(34, 22, 27, 228))
            body.setColorAt(1, QColor(19, 13, 17, 236))
        p.fillPath(path, body)
        p.setPen(QPen(QColor(122, 31, 43, 42) if LIGHT
                      else QColor(255, 235, 220, 24), 1))
        p.setBrush(Qt.NoBrush)
        p.drawPath(path)
        if not self.square and self.width() > 80:
            # نوار باریک نارنجی→طلایی روی لبه‌ی بالا (امضای ساندکلاد)
            p.save()
            p.setClipPath(path)
            accent = QLinearGradient(0, 0, self.width(), 0)
            accent.setColorAt(0, _tint(ORANGE, 150 if LIGHT else 190))
            accent.setColorAt(0.55, _tint(ORANGE_GOLD, 170))
            accent.setColorAt(1, _tint(GOLD, 60))
            p.setPen(Qt.NoPen)
            p.setBrush(accent)
            p.drawRect(QRectF(self.radius, 0,
                              self.width() - 2 * self.radius, 2.5))
            p.restore()
        p.end()


def _reduced_motion():
    """True وقتی کاربر در ویندوز انیمیشن‌ها را خاموش کرده باشد."""
    if sys.platform != "win32":
        return False
    try:
        import ctypes
        enabled = ctypes.c_int(1)
        # SPI_GETCLIENTAREAANIMATION
        ctypes.windll.user32.SystemParametersInfoW(
            0x1042, 0, ctypes.byref(enabled), 0)
        return not enabled.value
    except Exception:
        return False


class TagEmblemWidget(QWidget):
    """نشان امضای TagNava: تگ زرشکی با بند و موج صدای طلایی، دوبعدی و متحرک.

    حرکت آرام و پیوسته است: تگ مثل آویز تاب می‌خورد و شناور است،
    میله‌های موج صدا می‌رقصند، برق طلایی هر چند ثانیه از روی تگ
    رد می‌شود و هاله‌ی نرم پشتش می‌تپد. حین اسکن/اعمال هاله و رقص
    میله‌ها پررنگ‌تر می‌شوند. با خاموش بودن انیمیشن ویندوز ثابت
    می‌ماند و وقتی دیده نمی‌شود repaint نمی‌کند.
    """

    def __init__(self, size=196):
        super().__init__()
        self.setFixedSize(size, size)
        self.setAttribute(Qt.WA_TransparentForMouseEvents)
        self._reduced = _reduced_motion()
        self._clock = AnimationClock.instance()
        if not self._reduced:
            self._clock.tick.connect(self._on_tick)

    def _on_tick(self):
        if self.isVisible():
            self.update()

    @staticmethod
    def _tag_path(s):
        """مسیر تگ در مختصات محلی (مرکز = مبدأ): نوک چپ، گوشه‌های گرد راست."""
        path = QPainterPath()
        path.moveTo(-0.34 * s, 0)
        path.lineTo(-0.16 * s, -0.20 * s)
        path.lineTo(0.28 * s, -0.20 * s)
        path.quadTo(0.34 * s, -0.20 * s, 0.34 * s, -0.14 * s)
        path.lineTo(0.34 * s, 0.14 * s)
        path.quadTo(0.34 * s, 0.20 * s, 0.28 * s, 0.20 * s)
        path.lineTo(-0.16 * s, 0.20 * s)
        path.closeSubpath()
        return path

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        s = float(self.width())
        clock = self._clock
        phase = 1.05 if self._reduced else clock.phase
        active = clock.mode == "active" and not self._reduced
        sway = 13.0 + 3.0 * math.sin(2 * math.pi * phase / 4.2)
        float_y = 0.012 * s * math.sin(2 * math.pi * phase / 2.8 + 1.0)
        # هاله‌ی طلایی تپنده پشت تگ
        pulse = 0.5 + 0.5 * math.sin(2 * math.pi * phase / 2.1)
        glow = QRadialGradient(s / 2, s / 2 + float_y, s * 0.48)
        base = 46 if active else 26
        glow.setColorAt(0, QColor(232, 179, 75, int(base + 22 * pulse)))
        glow.setColorAt(0.65, QColor(156, 36, 56, int(18 + 12 * pulse)))
        glow.setColorAt(1, QColor(156, 36, 56, 0))
        p.setPen(Qt.NoPen)
        p.setBrush(glow)
        p.drawEllipse(self.rect())
        p.save()
        p.translate(s / 2, s / 2 + float_y)
        p.rotate(sway)
        tag = self._tag_path(s)
        # بند طلایی: حلقه‌ای از سوراخ تگ به بالا (پشت بدنه)
        hole = QPointF(-0.235 * s, 0)
        p.setPen(QPen(QColor(GOLD), max(2.2, s * 0.013),
                      Qt.SolidLine, Qt.RoundCap))
        p.setBrush(Qt.NoBrush)
        string = QPainterPath()
        string.moveTo(hole + QPointF(-0.01 * s, -0.03 * s))
        string.cubicTo(QPointF(-0.38 * s, -0.16 * s),
                       QPointF(-0.34 * s, -0.40 * s),
                       QPointF(-0.20 * s, -0.40 * s))
        string.cubicTo(QPointF(-0.07 * s, -0.40 * s),
                       QPointF(-0.10 * s, -0.16 * s),
                       hole + QPointF(0.025 * s, -0.025 * s))
        p.drawPath(string)
        # سایه‌ی نرم زیر تگ
        p.save()
        p.translate(0, 0.028 * s)
        p.setPen(Qt.NoPen)
        p.setBrush(QColor(0, 0, 0, 95))
        p.drawPath(tag)
        p.restore()
        # بدنه‌ی زرشکی با لبه‌ی طلایی
        body = QLinearGradient(-0.34 * s, -0.20 * s, 0.34 * s, 0.20 * s)
        body.setColorAt(0, QColor("#a52a3a"))
        body.setColorAt(0.55, QColor("#7a1226"))
        body.setColorAt(1, QColor("#4d0a18"))
        p.setPen(QPen(QColor(GOLD), max(2.0, s * 0.012)))
        p.setBrush(body)
        p.drawPath(tag)
        # برق طلایی عبوری، بریده‌شده داخل تگ
        p.save()
        p.setClipPath(tag)
        frac = ((phase + 0.6) / 4.2) % 1.0
        band_x = (-0.52 + 1.15 * frac) * s
        shimmer = QLinearGradient(band_x - 0.09 * s, 0,
                                  band_x + 0.09 * s, 0)
        shimmer.setColorAt(0, QColor(247, 234, 210, 0))
        shimmer.setColorAt(0.5, QColor(247, 234, 210, 64))
        shimmer.setColorAt(1, QColor(247, 234, 210, 0))
        p.setPen(Qt.NoPen)
        p.setBrush(shimmer)
        band = QPainterPath()
        band.moveTo(band_x - 0.02 * s, -0.24 * s)
        band.lineTo(band_x + 0.16 * s, -0.24 * s)
        band.lineTo(band_x + 0.02 * s, 0.24 * s)
        band.lineTo(band_x - 0.16 * s, 0.24 * s)
        band.closeSubpath()
        p.drawPath(band)
        p.restore()
        # سوراخ تگ با حلقه‌ی طلایی
        p.setPen(QPen(QColor(GOLD), max(2.0, s * 0.012)))
        p.setBrush(QColor("#2a060d"))
        hr = 0.034 * s
        p.drawEllipse(QRectF(hole.x() - hr, hole.y() - hr, 2 * hr, 2 * hr))
        # موج صدای کرم/طلایی؛ میله‌ها با فاز خودشان می‌رقصند
        base_h = (0.10, 0.17, 0.24, 0.15, 0.27, 0.19, 0.11)
        amp = 0.42 if active else 0.30
        for i, h0 in enumerate(base_h):
            level = 1.0 - amp / 2 + amp * (
                0.5 + 0.5 * math.sin(phase * 2.4 + i * 0.9))
            bar_h = min(0.30, h0 * level) * s
            bar_w = 0.026 * s
            x = (-0.075 + i * 0.055) * s
            grad = QLinearGradient(0, -bar_h / 2, 0, bar_h / 2)
            grad.setColorAt(0, QColor(ORANGE))
            grad.setColorAt(0.5, QColor(GOLD))
            grad.setColorAt(1, QColor(CREAM))
            p.setPen(Qt.NoPen)
            p.setBrush(grad)
            p.drawRoundedRect(QRectF(x - bar_w / 2, -bar_h / 2,
                                     bar_w, bar_h), bar_w / 2, bar_w / 2)
        # نت کوچک گوشه‌ی بالا-راست تگ (کشیده‌شده، نه فونت)
        p.setBrush(QColor(CREAM))
        head = QPointF(0.245 * s, -0.105 * s)
        p.save()
        p.translate(head)
        p.rotate(-20)
        p.drawEllipse(QRectF(-0.021 * s, -0.014 * s,
                             0.042 * s, 0.028 * s))
        p.restore()
        stem_x = head.x() + 0.018 * s
        p.setPen(QPen(QColor(CREAM), max(1.8, s * 0.009),
                      Qt.SolidLine, Qt.RoundCap))
        p.drawLine(QPointF(stem_x, head.y()),
                   QPointF(stem_x, head.y() - 0.075 * s))
        flag = QPainterPath()
        flag.moveTo(stem_x, head.y() - 0.075 * s)
        flag.quadTo(stem_x + 0.045 * s, head.y() - 0.062 * s,
                    stem_x + 0.038 * s, head.y() - 0.018 * s)
        flag.quadTo(stem_x + 0.024 * s, head.y() - 0.042 * s,
                    stem_x, head.y() - 0.038 * s)
        flag.closeSubpath()
        p.setPen(Qt.NoPen)
        p.drawPath(flag)
        p.restore()
        p.end()


class EqualizerWidget(QWidget):
    """اکولایزر کوچک: میله‌های طلایی/شرابی که حین اسکن/اعمال می‌رقصند
    و در حالت عادی کوتاه و ثابت‌اند."""

    def __init__(self, width=54, height=30, bars=7):
        super().__init__()
        self.setFixedSize(width, height)
        self._bars = bars
        self.active = False
        self._clock = AnimationClock.instance()
        self._clock.tick.connect(self._on_tick)

    def set_active(self, active):
        self.active = active
        self.update()

    def _on_tick(self):
        if self.active and self.isVisible():
            self.update()

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        w, h = self.width(), self.height()
        gap = 3
        bar_w = (w - gap * (self._bars - 1)) / self._bars
        phase = self._clock.phase
        idle = (0.38, 0.72, 0.52, 0.95, 0.60, 0.82, 0.44)
        for i in range(self._bars):
            if self.active:
                level = 0.30 + 0.70 * abs(math.sin(
                    phase * (2.6 + i * 0.55) + i * 1.35)) \
                    * (0.72 + 0.28 * math.sin(phase * 5.1 + i * 2.2))
            else:
                level = idle[i % len(idle)]
            # میله‌ها دور محور وسط آینه‌ای‌اند، مثل موج ساندکلاد
            bar_h = max(4.0, h * min(level, 1.0))
            x = i * (bar_w + gap)
            y = (h - bar_h) / 2
            grad = QLinearGradient(0, y, 0, y + bar_h)
            grad.setColorAt(0, QColor(ORANGE))
            grad.setColorAt(0.5, QColor(GOLD))
            grad.setColorAt(1, QColor("#9c2438"))
            p.setPen(Qt.NoPen)
            p.setBrush(grad)
            p.drawRoundedRect(QRectF(x, y, bar_w, bar_h),
                              bar_w / 2, bar_w / 2)
        p.end()


class GradientRuleWidget(QWidget):
    """خط باریک گرادیانی شرابی→نارنجی→طلایی با لوزی طلایی وسط.

    جداکننده‌ی تزئینی هیرو و تنظیمات؛ جای نوار موج تکراری را گرفته
    تا اکولایزر فقط یک جا (بالای هیرو) دیده شود.
    """

    def __init__(self, height=12):
        super().__init__()
        self.setFixedHeight(height)
        self.setAttribute(Qt.WA_TransparentForMouseEvents)

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        w, h = self.width(), self.height()
        if w < 60:
            p.end()
            return
        cy = h / 2
        grad = QLinearGradient(0, 0, w, 0)
        grad.setColorAt(0, _tint("#9c2438", 0))
        grad.setColorAt(0.18, _tint("#9c2438", 190))
        grad.setColorAt(0.5, _tint(ORANGE, 220))
        grad.setColorAt(0.82, _tint(GOLD, 190))
        grad.setColorAt(1, _tint(GOLD, 0))
        p.setPen(Qt.NoPen)
        p.setBrush(grad)
        p.drawRoundedRect(QRectF(0, cy - 1.4, w, 2.8), 1.4, 1.4)
        # لوزی طلایی وسط خط، با هاله‌ی نرم
        d = 4.6
        p.setBrush(_tint(GOLD, 70))
        p.drawEllipse(QRectF(w / 2 - d * 1.9, cy - d * 1.9,
                             d * 3.8, d * 3.8))
        p.save()
        p.translate(w / 2, cy)
        p.rotate(45)
        p.setBrush(QColor(GOLD))
        p.drawRoundedRect(QRectF(-d / 2, -d / 2, d, d), 1.2, 1.2)
        p.restore()
        p.end()


class SpinnerWidget(QWidget):
    """حلقه‌ی لودینگ به سبک Muse: ۷۰٪ حلقه پیوسته است و ۳۰٪ باقی
    به‌صورت یک کمان جدا در ادامه‌اش می‌چرخد. رنگ از طلایی تا شرابی،
    هم‌رنگ اکولایزر. فقط حین اسکن دیده می‌شود."""

    def __init__(self, size=96):
        super().__init__()
        self.setFixedSize(size, size)
        self._clock = AnimationClock.instance()
        self._clock.tick.connect(self._on_tick)

    def _on_tick(self):
        if self.isVisible():
            self.update()

    def paintEvent(self, _event):
        from PySide6.QtGui import QPen, QConicalGradient
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        s = self.width()
        margin = s * 0.10
        rect = QRectF(margin, margin, s - 2 * margin, s - 2 * margin)
        grad = QConicalGradient(s / 2, s / 2, 0)
        grad.setColorAt(0.0, QColor(GOLD))
        grad.setColorAt(0.5, QColor("#c65a2e"))
        grad.setColorAt(1.0, QColor("#9c2438"))
        pen = QPen(grad, s * 0.085)
        pen.setCapStyle(Qt.RoundCap)
        p.setPen(pen)
        p.setBrush(Qt.NoBrush)
        head = int((self._clock.phase * 140) % 360) * 16
        # کمان اصلی: ۷۰٪ حلقه
        p.drawArc(rect, head, int(0.70 * 360) * 16)
        # کمان جدا: در ادامه‌ی همان حلقه، با یک فاصله‌ی خالی
        gap = int(0.07 * 360) * 16
        p.drawArc(rect, head + int(0.70 * 360) * 16 + gap,
                  int(0.16 * 360) * 16)
        p.end()


class ShimmerProgressBar(QProgressBar):
    """نوار پیشرفت با برق متحرک روی بخش پرشده (و حرکت در حالت نامعین)."""

    def __init__(self):
        super().__init__()
        self.setTextVisible(False)
        self._clock = AnimationClock.instance()
        self._clock.tick.connect(self._on_tick)

    def _on_tick(self):
        if self.isVisible():
            self.update()

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        rect = QRectF(0.5, 0.5, self.width() - 1, self.height() - 1)
        radius = rect.height() / 2
        track = QPainterPath()
        track.addRoundedRect(rect, radius, radius)
        p.fillPath(track, QColor(122, 31, 43, 30) if LIGHT
                   else QColor(255, 255, 255, 26))
        p.setPen(QPen(QColor(122, 31, 43, 40) if LIGHT
                      else QColor(255, 255, 255, 36), 1))
        p.setBrush(Qt.NoBrush)
        p.drawPath(track)
        # بخش پرشده؛ در حالت نامعین (range صفر) تکه‌ی متحرک
        if self.maximum() > self.minimum():
            frac = (self.value() - self.minimum()) \
                / (self.maximum() - self.minimum())
            fill_w = rect.width() * max(0.0, min(1.0, frac))
            fill_x = rect.x() + rect.width() - fill_w  # راست‌چین پر می‌شود
        else:
            fill_w = rect.width() * 0.32
            travel = (self._clock.phase * 0.45) % 1.35 - 0.175
            fill_x = rect.x() + rect.width() * travel
        if fill_w <= 2:
            p.end()
            return
        fill = QPainterPath()
        fill.addRoundedRect(QRectF(fill_x, rect.y(), fill_w, rect.height()),
                            radius, radius)
        grad = QLinearGradient(fill_x, 0, fill_x + fill_w, 0)
        grad.setColorAt(0, QColor(GOLD))
        grad.setColorAt(0.45, QColor("#c0392b"))
        grad.setColorAt(1, QColor("#7a1f2b"))
        p.save()
        p.setClipPath(track)
        p.fillPath(fill, grad)
        # برق متحرک روی بخش پرشده
        shine_w = max(46.0, fill_w * 0.35)
        shine_x = fill_x + ((self._clock.phase * 0.55) % 1.4 - 0.2) \
            * (fill_w + shine_w) - shine_w / 2
        shine = QLinearGradient(shine_x, 0, shine_x + shine_w, 0)
        shine.setColorAt(0, QColor(255, 255, 255, 0))
        shine.setColorAt(0.5, QColor(255, 246, 220, 110))
        shine.setColorAt(1, QColor(255, 255, 255, 0))
        p.setClipPath(fill)
        p.fillRect(QRectF(fill_x, rect.y(), fill_w, rect.height()), shine)
        p.restore()
        p.end()


def cover_tile(text, size=40):
    """کاشی رنگی شبیه کاور آلبوم با حرف اول اسم (رنگ ثابت از روی اسم)."""
    digest = hashlib.md5(text.encode("utf-8")).digest()
    hue = digest[0] / 255.0
    base = QColor.fromHsvF(hue, 0.55, 0.62)
    deep = QColor.fromHsvF(hue, 0.72, 0.30)
    pix = QPixmap(size, size)
    pix.fill(Qt.transparent)
    p = QPainter(pix)
    p.setRenderHint(QPainter.Antialiasing)
    grad = QLinearGradient(0, 0, size, size)
    grad.setColorAt(0, base)
    grad.setColorAt(1, deep)
    path = QPainterPath()
    radius = max(8.0, size * 0.22)
    path.addRoundedRect(0, 0, size, size, radius, radius)
    p.fillPath(path, grad)
    gloss = QLinearGradient(0, 0, 0, size)
    gloss.setColorAt(0, QColor(255, 255, 255, 88))
    gloss.setColorAt(0.5, QColor(255, 255, 255, 10))
    gloss.setColorAt(1, QColor(255, 255, 255, 0))
    p.fillPath(path, gloss)
    p.setPen(QPen(QColor(255, 255, 255, 70), 1))
    p.setBrush(Qt.NoBrush)
    p.drawPath(path)
    p.setPen(QColor(255, 255, 255, 240))
    letter = next((ch for ch in text if ch.isalpha()), "♪")
    font = QFont(FONT_FAMILY, int(size * 0.42))
    font.setWeight(QFont.ExtraBold)
    p.setFont(font)
    p.drawText(pix.rect(), Qt.AlignCenter, letter.upper())
    if size >= 46:
        # موج کوچک پایین کاشی بزرگ، امضای ساندکلاد روی کاور
        p.save()
        p.setClipPath(path)
        p.setPen(Qt.NoPen)
        p.setBrush(QColor(255, 255, 255, 120))
        bw = max(2.0, size * 0.045)
        total = 5 * bw + 4 * bw * 0.8
        x0 = (size - total) / 2
        for i, lvl in enumerate((0.4, 0.75, 1.0, 0.6, 0.85)):
            bh = size * 0.13 * lvl
            p.drawRoundedRect(
                QRectF(x0 + i * bw * 1.8, size - bh - size * 0.07, bw, bh),
                bw / 2, bw / 2)
        p.restore()
    p.end()
    return pix


def _tint(color, alpha):
    c = QColor(color)
    c.setAlpha(alpha)
    return c


def _lighten(color, factor=0.45):
    """رنگ وضعیت را به سمت کرم می‌برد تا روی زمینه‌ی تیره خواناتر شود."""
    c = QColor(color)
    cream = QColor(CREAM)
    return QColor(
        int(c.red() + (cream.red() - c.red()) * factor),
        int(c.green() + (cream.green() - c.green()) * factor),
        int(c.blue() + (cream.blue() - c.blue()) * factor))


class GlowDot(QWidget):
    """نقطه‌ی رنگی کوچک با هاله‌ی نور ملایم (سایدبار و قرص وضعیت)."""

    def __init__(self, color, size=14):
        super().__init__()
        self.color = QColor(color)
        self.setFixedSize(size, size)

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        c = self.width() / 2
        glow = QRadialGradient(c, c, c)
        glow.setColorAt(0, _tint(self.color, 110))
        glow.setColorAt(1, _tint(self.color, 0))
        p.setPen(Qt.NoPen)
        p.setBrush(glow)
        p.drawEllipse(self.rect())
        r = self.width() * 0.21
        p.setBrush(self.color)
        p.drawEllipse(QRectF(c - r, c - r, 2 * r, 2 * r))
        p.setBrush(_tint("#ffffff", 160))
        hr = r * 0.42
        p.drawEllipse(QRectF(c - hr, c - r * 0.72, 2 * hr, 2 * hr))
        p.end()


class StatusPill(QWidget):
    """قرص وضعیت: کپسول کاملاً گرد، پس‌زمینه‌ی شفاف رنگی، حاشیه‌ی هم‌رنگ
    و نقطه‌ی درخشان کنار متن — به‌جای باکس تخت قبلی."""

    def __init__(self, status, compact=False):
        super().__init__()
        self.status = status
        self.text = PILL_LABELS.get(status, status)
        self.color = QColor(STATUS_COLORS.get(status, "#cccccc"))
        font = QFont(FONT_FAMILY, 9 if compact else 10)
        font.setWeight(QFont.Bold)
        self._font = font
        text_w = QFontMetrics(font).horizontalAdvance(self.text)
        # نقطه + فاصله + متن + حاشیه‌های دو طرف
        self.setFixedSize(text_w + (42 if compact else 46),
                          26 if compact else 32)

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        rect = QRectF(0.75, 0.75, self.width() - 1.5, self.height() - 1.5)
        radius = rect.height() / 2
        # پس‌زمینه‌ی شفاف با گرادیان ملایم عمودی
        grad = QLinearGradient(0, 0, 0, self.height())
        grad.setColorAt(0, _tint(self.color, 64))
        grad.setColorAt(1, _tint(self.color, 30))
        path = QPainterPath()
        path.addRoundedRect(rect, radius, radius)
        p.fillPath(path, grad)
        # برق بالای کپسول
        sheen = QLinearGradient(0, 0, 0, self.height() / 2)
        sheen.setColorAt(0, _tint("#ffffff", 26))
        sheen.setColorAt(1, _tint("#ffffff", 0))
        p.save()
        p.setClipPath(path)
        p.fillRect(QRectF(0, 0, self.width(), self.height() / 2), sheen)
        p.restore()
        # حاشیه‌ی هم‌رنگ
        p.setPen(QPen(_tint(self.color, 150), 1))
        p.setBrush(Qt.NoBrush)
        p.drawPath(path)
        # نقطه‌ی درخشان سمت راست (شروع متن فارسی)
        cy = self.height() / 2
        dot_x = self.width() - 17
        glow = QRadialGradient(dot_x, cy, 9)
        glow.setColorAt(0, _tint(self.color, 130))
        glow.setColorAt(1, _tint(self.color, 0))
        p.setPen(Qt.NoPen)
        p.setBrush(glow)
        p.drawEllipse(QRectF(dot_x - 9, cy - 9, 18, 18))
        p.setBrush(self.color)
        p.drawEllipse(QRectF(dot_x - 3.2, cy - 3.2, 6.4, 6.4))
        p.setBrush(_tint("#ffffff", 170))
        p.drawEllipse(QRectF(dot_x - 1.4, cy - 2.6, 2.8, 2.8))
        # متن
        p.setPen(_lighten(self.color))
        p.setFont(self._font)
        text_rect = QRectF(10, 0, self.width() - 34, self.height())
        p.drawText(text_rect, Qt.AlignRight | Qt.AlignVCenter, self.text)
        p.end()


def rounded_cover(data, size=40):
    # بایت عکس کاور -> کاشی مربعی گوشه‌گرد با برش مرکزی؛ نامعتبر: None
    img = QImage.fromData(data) if data else QImage()
    if img.isNull():
        return None
    side = min(img.width(), img.height())
    x = (img.width() - side) // 2
    y = (img.height() - side) // 2
    img = img.copy(x, y, side, side).scaled(
        size, size, Qt.IgnoreAspectRatio, Qt.SmoothTransformation)
    pix = QPixmap(size, size)
    pix.fill(Qt.transparent)
    p = QPainter(pix)
    p.setRenderHint(QPainter.Antialiasing)
    path = QPainterPath()
    radius = max(8.0, size * 0.22)
    path.addRoundedRect(0, 0, size, size, radius, radius)
    p.setClipPath(path)
    p.drawImage(0, 0, img)
    p.setClipping(False)
    p.setPen(QPen(QColor(255, 255, 255, 70), 1))
    p.setBrush(Qt.NoBrush)
    p.drawPath(path)
    p.end()
    return pix


def thumb_url(url):
    # برای کاشی کوچک نسخه‌ی ۱۰۰ پیکسلی iTunes کافی و سریع‌تر است
    return re.sub(r"/\d+x\d+bb\.", "/100x100bb.", url or "")


class CoverWorker(QThread):
    # کاورها در نخ جدا: اولویت پیشنهاد رسمی، بعد کاور داخل فایل،
    # وگرنه کاشی حرف اول می‌ماند؛ خطاها بی‌صدا رد می‌شوند
    cover = Signal(int, int, bytes)  # نسل رندر، ردیف، بایت عکس

    def __init__(self, generation, tasks, cache):
        super().__init__()
        self.generation = generation
        self.tasks = tasks
        self.cache = cache
        self._cancelled = False

    def cancel(self):
        self._cancelled = True

    def run(self):
        for row, url, path, fmt in self.tasks:
            if self._cancelled:
                return
            data = self._fetch(url) if url else None
            if not data and path:
                try:
                    data = engine._extract_cover(path, fmt)
                except Exception:
                    data = None
            if data:
                self.cover.emit(self.generation, row, data)

    def _fetch(self, url):
        url = thumb_url(url)
        if url in self.cache:
            return self.cache[url]
        try:
            req = urllib.request.Request(
                url, headers={"User-Agent": "TagNava/1.0"})
            with urllib.request.urlopen(req, timeout=12) as resp:
                data = resp.read()
        except Exception:
            return None
        if data[:3] == b"\xff\xd8\xff" or data[:8] == b"\x89PNG\r\n\x1a\n":
            self.cache[url] = data
            return data
        return None


class ScanWorker(QThread):
    progress = Signal(int, int, str)
    row_found = Signal(dict)
    done = Signal(list)
    failed = Signal(str, bool)  # متن خطا، خطای شبکه است؟

    def __init__(self, folder, resume_rows=None, duplicates=False,
                 online=True):
        self.online = online
        super().__init__()
        self.folders = [folder] if isinstance(folder, (str, Path)) \
            else list(folder)
        self.folder = self.folders[0] if self.folders else ""
        self.resume_rows = list(resume_rows or [])
        self.duplicates = duplicates
        self._cancelled = False

    def cancel(self):
        self._cancelled = True

    def _checkpoint(self, rows, phase="scan"):
        try:
            engine.save_checkpoint(self.folder,
                                   {"phase": phase, "scan_rows": rows,
                                    "folders": self.folders})
        except Exception:
            pass  # چک‌پوینت نباید خود اسکن را بشکند

    def run(self):
        rows = list(self.resume_rows)
        try:
            self.progress.emit(0, 0, "اسکن پوشه…")
            infos = engine.scan_folders(self.folders)
            done_paths = {r["path"] for r in rows if r.get("path")}
            done_files = {r["file"] for r in rows}
            searcher = engine.Searcher(BASE / "search_cache.json",
                                       online=self.online)
            for info in infos:
                if self._cancelled:
                    self._checkpoint(rows)
                    searcher.save_cache()
                    return
                if info.get("path") in done_paths or \
                        (not info.get("path")
                         and info["file"] in done_files):
                    continue  # از چک‌پوینت آمده؛ دوباره شناسایی نمی‌شود
                row = engine.match_row(info, searcher)
                rows.append(row)
                self.row_found.emit(row)
                self.progress.emit(len(rows), len(infos),
                                   "شناسایی آهنگ‌ها…")
                if len(rows) % engine.CHECKPOINT_EVERY == 0:
                    self._checkpoint(rows)
                    searcher.save_cache()
            searcher.save_cache()
            if self.duplicates:
                engine.detect_duplicates(rows)
            else:
                engine.clear_duplicate_marks(rows)
            # اسکن کامل هم چک‌پوینت دارد تا بستن برنامه نتایج را نبرد
            self._checkpoint(rows, phase="scanned")
            self.done.emit(rows)
        except Exception as exc:  # noqa: BLE001 - نمایش خطا به کاربر
            is_network = engine.is_network_error(exc)
            if rows or is_network:
                # نقطه‌ی دقیق قطع‌شدن ذخیره می‌شود، حتی اگر هنوز
                # آهنگی شناسایی نشده باشد
                self._checkpoint(rows)
            self.failed.emit(str(exc), is_network)


class ActionWorker(QThread):
    """اعمال / تغییر نام / بازگردانی در نخ جدا تا رابط قفل نشود."""
    done = Signal(str)
    failed = Signal(str)

    def __init__(self, fn):
        super().__init__()
        self.fn = fn

    def run(self):
        try:
            self.done.emit(self.fn())
        except Exception as exc:  # noqa: BLE001
            self.failed.emit(str(exc))


class ApplyWorker(QThread):
    """اعمال تغییرات آهنگ‌به‌آهنگ با گزارش زنده‌ی مرحله و پیشرفت.

    هر آهنگ جدا با engine.apply_rows اعمال می‌شود تا رابط بتواند
    درصد، آهنگ فعلی و مرحله‌اش را نشان دهد و بین آهنگ‌ها لغو شود.
    """
    item_started = Signal(int)          # شماره در صف
    stage_changed = Signal(int, str)    # شماره در صف، متن مرحله
    item_done = Signal(int, bool, str)  # شماره، موفق؟، توضیح/خطا
    all_done = Signal(dict)
    network_failed = Signal(dict)  # قطع نت: همان لحظه دیالوگ ادامه

    def __init__(self, folder, rows, scan_rows=None,
                 applied_files=None, queue_rows=None, online=True):
        self.online = online
        super().__init__()
        self.folders = [folder] if isinstance(folder, (str, Path)) \
            else list(folder)
        self.folder = self.folders[0] if self.folders else ""
        self.rows = rows
        self.scan_rows = scan_rows or []
        self.applied_files = list(applied_files or [])
        # صف کامل (شامل انجام‌شده‌های قبل از چک‌پوینت) برای ادامه
        self.queue_rows = queue_rows or rows
        self._cancelled = False

    def cancel(self):
        self._cancelled = True

    def _checkpoint(self):
        try:
            engine.save_checkpoint(self.folder, {
                "phase": "apply",
                "folders": self.folders,
                "scan_rows": self.scan_rows,
                "apply_queue": self.queue_rows,
                "applied_files": self.applied_files,
            })
        except Exception:
            pass

    def run(self):
        result = {"applied": 0, "deleted": 0, "failed": 0, "skipped": 0,
                  "with_cover": 0, "with_lyrics": 0, "errors": [],
                  "cancelled": False}
        self._checkpoint()  # از همان اول قابل ادامه باشد
        processed = len(self.applied_files)
        for i, row in enumerate(self.rows):
            if self._cancelled:
                result["cancelled"] = True
                result["skipped"] = len(self.rows) - i
                break
            self.item_started.emit(i)
            is_delete = bool(row.get("_delete_duplicate"))
            try:
                row_folder = str(Path(row["path"]).parent)
                if not engine.is_in_selected_folders(row["path"],
                                                     self.folders):
                    raise ValueError("بعضی آهنگ‌ها مال پوشه‌های "
                                     "انتخاب‌شده نیستند")
                if is_delete:
                    d = engine.delete_duplicate(
                        row_folder, row,
                        stage=lambda text, _r, i=i:
                        self.stage_changed.emit(i, text))
                    d = {"applied": d["deleted"], "with_cover": 0,
                         "with_lyrics": 0, "errors": []}
                else:
                    d = engine.apply_rows(
                        row_folder, [row], online=self.online,
                        stage=lambda text, _r, i=i:
                        self.stage_changed.emit(i, text))
            except Exception as exc:  # noqa: BLE001
                if engine.is_network_error(exc):
                    # قطع نت: همین‌جا می‌ایستد؛ آهنگ فعلی اعمال نشده و
                    # در ادامه دوباره تلاش می‌شود، انجام‌شده‌ها در
                    # چک‌پوینت‌اند
                    self._checkpoint()
                    result["network_error"] = True
                    result["skipped"] = len(self.rows) - i
                    self.network_failed.emit(result)
                    return
                # خطای یک آهنگ، بقیه ادامه
                d = {"applied": 0, "with_cover": 0, "with_lyrics": 0,
                     "errors": [f"{row.get('file', '')}: {exc}"]}
            if d["applied"]:
                if is_delete:
                    result["deleted"] += 1
                else:
                    result["applied"] += 1
                if row["path"] not in self.applied_files:
                    self.applied_files.append(row["path"])
                result["with_cover"] += d.get("with_cover", 0)
                result["with_lyrics"] += d.get("with_lyrics", 0)
                if is_delete:
                    bits = ["فایل تکراری حذف شد"]
                else:
                    bits = ["تگ رسمی نوشته شد"]
                    if d.get("with_cover"):
                        bits.append("کاور")
                    if d.get("with_lyrics"):
                        bits.append("متن آهنگ")
                    if d.get("renamed"):
                        bits.append("تغییر نام")
                self.item_done.emit(i, True, " + ".join(bits))
            else:
                result["failed"] += 1
                error = d["errors"][0] if d["errors"] else "خطای نامشخص"
                result["errors"].append(error)
                self.item_done.emit(i, False, error)
            processed += 1
            if processed % engine.CHECKPOINT_EVERY == 0:
                self._checkpoint()
        # لغو/قطع: چک‌پوینت می‌ماند؛ پایان کامل هم تا «پایان کار» می‌ماند
        self._checkpoint()
        self.all_done.emit(result)


def rounded_icon_pixmap(size, radius):
    """عکس برنامه با گوشه‌ی گرد، مثل آیکون اندروید."""
    icon_path = resource_dir() / "icon.png"
    if not icon_path.exists():
        return None
    src = QPixmap(str(icon_path)).scaled(
        size, size, Qt.KeepAspectRatioByExpanding, Qt.SmoothTransformation)
    out = QPixmap(size, size)
    out.fill(Qt.transparent)
    painter = QPainter(out)
    painter.setRenderHint(QPainter.Antialiasing)
    path = QPainterPath()
    path.addRoundedRect(QRectF(0, 0, size, size), radius, radius)
    painter.setClipPath(path)
    painter.drawPixmap(0, 0, src)
    painter.end()
    return out


class GearButton(QWidget):
    """دکمه‌ی سه‌خط؛ با کلیک نیم دور می‌چرخد و سایدبار را باز می‌کند."""
    clicked = Signal()

    def __init__(self, size=40, parent=None):
        super().__init__(parent)
        self.setFixedSize(size, size)
        self.setCursor(Qt.PointingHandCursor)
        self.setMouseTracking(True)
        self._hover = False
        self._angle = 0.0
        self._anim = QPropertyAnimation(self, b"angle", self)
        self._anim.setDuration(600)
        self._anim.setEasingCurve(QEasingCurve.OutCubic)

    def _get_angle(self):
        return self._angle

    def _set_angle(self, value):
        self._angle = value
        self.update()

    angle = Property(float, _get_angle, _set_angle)

    def set_open(self, is_open):
        """باز: نیم‌دور جلو؛ بسته: همان مسیر برگشت. کلیک تند انیمیشن
        قبلی را از زاویه‌ی فعلی به سمت هدف جدید برمی‌گرداند، پس زاویه
        انباشته نمی‌شود و جهت چرخش همیشه با باز/بسته عوض می‌شود."""
        target = 0.0 if is_open else 180.0
        self._anim.stop()
        distance = abs(target - self._angle)
        if distance < 0.5:
            self._set_angle(target)
            return
        self._anim.setDuration(max(90, int(600 * distance / 180)))
        self._anim.setStartValue(self._angle)
        self._anim.setEndValue(target)
        self._anim.start()

    def mousePressEvent(self, event):
        self.clicked.emit()

    def enterEvent(self, event):
        self._hover = True
        self.update()
        super().enterEvent(event)

    def leaveEvent(self, event):
        self._hover = False
        self.update()
        super().leaveEvent(event)

    def paintEvent(self, _event):
        # سه خط با QPainter کشیده می‌شود، نه گلیف ☰؛ گلیف فونت ضخیم و تار بود
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        w, h = self.width(), self.height()
        if self._hover:
            p.setPen(Qt.NoPen)
            p.setBrush(QColor(122, 31, 43, 28) if LIGHT
                       else QColor(255, 255, 255, 22))
            p.drawRoundedRect(QRectF(2, 2, w - 4, h - 4), 10, 10)
        p.translate(w / 2, h / 2)
        p.rotate(self._angle)
        line_w, line_h, gap = 20.0, 2.6, 5.2
        p.setPen(Qt.NoPen)
        p.setBrush(QColor(text_color()))
        for i in (-1, 0, 1):
            y = i * (line_h + gap) - line_h / 2
            p.drawRoundedRect(QRectF(-line_w / 2, y, line_w, line_h),
                              line_h / 2, line_h / 2)
        p.end()


class NavIcon(QWidget):
    """آیکون برداری ردیف‌های منو؛ با QPainter کشیده می‌شود، نه ایموجی/گلیف.

    هر آیکون مربوط به بخش خودش است (قلب=سلیقه، صورتک=حال‌وهوا،
    سپر=حریم خصوصی و…) و همه با یک ضخامت و رنگ طلایی، داخل دایره‌ی
    نرم هم‌سبک نشان اندروید (iconBadge) کشیده می‌شوند.
    """

    def __init__(self, name, parent=None):
        super().__init__(parent)
        self._name = name
        self.setFixedSize(32, 32)

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        gold = QColor("#c96a08" if LIGHT else "#f59e2e")
        p.setPen(Qt.NoPen)
        bg = QColor(gold)
        bg.setAlpha(56 if LIGHT else 41)
        p.setBrush(bg)
        p.drawEllipse(QRectF(0, 0, 32, 32))
        # فضای طراحی ۲۴×۲۴ وسط دایره
        p.translate(4, 4)
        pen = QPen(gold, 1.9, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin)
        p.setPen(pen)
        p.setBrush(Qt.NoBrush)
        name = self._name

        def path(*pts):
            q = QPainterPath(QPointF(*pts[0]))
            for pt in pts[1:]:
                q.lineTo(QPointF(*pt))
            return q

        def heart(cx, cy, s):
            q = QPainterPath(QPointF(cx, cy + 0.32 * s))
            q.cubicTo(cx - 0.55 * s, cy - 0.05 * s, cx - 0.38 * s,
                      cy - 0.48 * s, cx - 0.16 * s, cy - 0.48 * s)
            q.cubicTo(cx - 0.05 * s, cy - 0.48 * s, cx, cy - 0.40 * s,
                      cx, cy - 0.30 * s)
            q.cubicTo(cx, cy - 0.40 * s, cx + 0.05 * s, cy - 0.48 * s,
                      cx + 0.16 * s, cy - 0.48 * s)
            q.cubicTo(cx + 0.38 * s, cy - 0.48 * s, cx + 0.55 * s,
                      cy - 0.05 * s, cx, cy + 0.32 * s)
            return q

        if name == "taste":  # قلب: سلیقه‌ی من
            p.drawPath(heart(12, 12.5, 17))
        elif name == "mood":  # صورتک خندان: حال‌وهوا
            p.drawEllipse(QRectF(4, 4, 16, 16))
            p.setBrush(gold)
            p.drawEllipse(QRectF(8.2, 9.2, 1.9, 1.9))
            p.drawEllipse(QRectF(13.9, 9.2, 1.9, 1.9))
            p.setBrush(Qt.NoBrush)
            p.drawArc(QRectF(7.5, 9, 9, 8), 200 * 16, 140 * 16)
        elif name == "restore":  # ساعت با پیکان برگشت: بازگردانی از بکاپ
            p.drawArc(QRectF(4.5, 4.5, 15, 15), 55 * 16, 300 * 16)
            p.drawPath(path((4.2, 4.6), (4.6, 9.2), (9.0, 8.4)))
            p.drawPath(path((12, 8.2), (12, 12.2), (15.2, 14)))
        elif name == "theme":  # خورشید: تم روشن
            p.drawEllipse(QRectF(8, 8, 8, 8))
            for i in range(8):
                a = math.radians(i * 45)
                p.drawLine(QPointF(12 + 6.4 * math.cos(a),
                                   12 + 6.4 * math.sin(a)),
                           QPointF(12 + 8.6 * math.cos(a),
                                   12 + 8.6 * math.sin(a)))
        elif name == "settings":  # چرخ‌دنده: تنظیمات
            for i in range(8):
                a = math.radians(i * 45)
                p.drawLine(QPointF(12 + 6.2 * math.cos(a),
                                   12 + 6.2 * math.sin(a)),
                           QPointF(12 + 8.8 * math.cos(a),
                                   12 + 8.8 * math.sin(a)))
            p.setBrush(bg)
            p.drawEllipse(QRectF(5.2, 5.2, 13.6, 13.6))
            p.drawEllipse(QRectF(9.6, 9.6, 4.8, 4.8))
        elif name == "update":  # پیکان دانلود در سینی: بررسی به‌روزرسانی
            p.drawPath(path((12, 4), (12, 14.5)))
            p.drawPath(path((7.5, 10.5), (12, 15), (16.5, 10.5)))
            p.drawPath(path((4.5, 15.5), (4.5, 19.5), (19.5, 19.5),
                            (19.5, 15.5)))
        elif name == "support":  # هدست: پشتیبانی
            p.drawArc(QRectF(4.5, 5, 15, 15), 0, 180 * 16)
            p.drawRoundedRect(QRectF(3.6, 12, 3.6, 6.4), 1.8, 1.8)
            p.drawRoundedRect(QRectF(16.8, 12, 3.6, 6.4), 1.8, 1.8)
            p.drawPath(path((18.6, 18.4), (18.6, 20), (14.5, 20)))
        elif name == "share":  # سه گره وصل: اشتراک‌گذاری
            p.drawLine(QPointF(9.2, 10.6), QPointF(14.8, 6.9))
            p.drawLine(QPointF(9.2, 13.4), QPointF(14.8, 17.1))
            p.setBrush(bg)
            for cx, cy in ((6.5, 12), (17.5, 5.5), (17.5, 18.5)):
                p.drawEllipse(QRectF(cx - 3, cy - 3, 6, 6))
        elif name == "privacy":  # سپر و تیک: حریم خصوصی
            q = QPainterPath(QPointF(12, 3.6))
            q.lineTo(QPointF(18.6, 6))
            q.cubicTo(18.6, 13, 16, 17.6, 12, 20.4)
            q.cubicTo(8, 17.6, 5.4, 13, 5.4, 6)
            q.closeSubpath()
            p.drawPath(q)
            p.drawPath(path((9, 11.8), (11.2, 14), (15.2, 9.4)))
        elif name == "donate":  # قلب بالای دست: حمایت از سازنده
            p.drawPath(heart(12, 9.6, 13))
            q = QPainterPath(QPointF(3.8, 16.8))
            q.cubicTo(7, 20.2, 17, 20.2, 20.2, 16.8)
            p.drawPath(q)
        elif name == "github":  # براکت کد: GitHub
            p.drawPath(path((8.5, 7), (4, 12), (8.5, 17)))
            p.drawPath(path((15.5, 7), (20, 12), (15.5, 17)))
            p.drawLine(QPointF(13.4, 5.4), QPointF(10.6, 18.6))
        elif name == "info":  # دایره و i: نسخه
            p.drawEllipse(QRectF(4, 4, 16, 16))
            p.setBrush(gold)
            p.drawEllipse(QRectF(11.05, 7.4, 1.9, 1.9))
            p.setBrush(Qt.NoBrush)
            p.drawLine(QPointF(12, 11.4), QPointF(12, 16.4))
        elif name == "cloud":  # ابر: جستجوی آنلاین
            q = QPainterPath(QPointF(7, 18.4))
            q.cubicTo(3.8, 18.4, 3, 13.8, 6.2, 12.8)
            q.cubicTo(7, 8.6, 12.4, 6.4, 15.4, 9)
            q.cubicTo(19.4, 9.4, 20.6, 18.4, 16.8, 18.4)
            q.closeSubpath()
            p.drawPath(q)
        p.end()


def _drawer_row_layout(icon, text):
    """چیدمان راست‌چین ردیف منو: آیکون و متن چسبیده به راست، مثل اندروید."""
    lay = QHBoxLayout()
    lay.setContentsMargins(10, 0, 10, 0)
    lay.setSpacing(10)
    icon_lab = NavIcon(icon)
    text_lab = QLabel(text)
    text_lab.setObjectName("drawerRowText")
    text_lab.setAlignment(Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
    for lab in (icon_lab, text_lab):
        lab.setAttribute(Qt.WA_TransparentForMouseEvents)
    lay.addWidget(icon_lab)
    lay.addWidget(text_lab)
    lay.addStretch(1)
    return lay


def make_drawer_row(icon, text, fn):
    btn = QPushButton()
    btn.setObjectName("drawerRow")
    btn.setLayoutDirection(Qt.RightToLeft)
    btn.setCursor(Qt.PointingHandCursor)
    btn.setFixedHeight(46)
    btn.setLayout(_drawer_row_layout(icon, text))
    btn.clicked.connect(fn)
    return btn


class ClickableFrame(QFrame):
    """قاب کلیک‌پذیر: کلیک روی هر جای ردیف/چیپ، سوییچش را عوض می‌کند."""

    def __init__(self, check=None, parent=None):
        super().__init__(parent)
        self._check = check
        if check is not None:
            self.setCursor(Qt.PointingHandCursor)

    def mousePressEvent(self, event):
        if event.button() == Qt.LeftButton and self._check is not None \
                and self._check.isEnabled():
            self._check.click()
            event.accept()
            return
        super().mousePressEvent(event)


def make_toggle_row(icon, text, check):
    """ردیف سوییچ با ارتفاع ثابت؛ کل ردیف (متن و آیکون هم) کلیک‌پذیر است."""
    wrap = ClickableFrame(check)
    wrap.setObjectName("toggleRow")
    wrap.setLayoutDirection(Qt.RightToLeft)
    wrap.setFixedHeight(46)
    lay = _drawer_row_layout(icon, text)
    lay.setContentsMargins(10, 0, 10, 0)
    check.setCursor(Qt.PointingHandCursor)
    lay.addWidget(check)
    wrap.setLayout(lay)
    return wrap


class SettingsPanel(QFrame):
    """سایدبار ثابت مثل منوی اندروید: آیکون بزرگ بالا (بدون اسم)، ردیف‌های منو."""

    def __init__(self, parent, callbacks):
        super().__init__(parent)
        self.setObjectName("settingsPanel")
        self._cb = callbacks
        self._open = True
        self._full_width = 252
        self.setMinimumWidth(0)
        self.setMaximumWidth(self._full_width)
        self._slide = QPropertyAnimation(self, b"maximumWidth", self)
        self._slide.setEasingCurve(QEasingCurve.OutCubic)
        self._slide.finished.connect(self._slide_finished)
        outer = QVBoxLayout(self)
        outer.setContentsMargins(0, 0, 0, 0)
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFrameShape(QFrame.NoFrame)
        outer.addWidget(scroll)
        inner = QWidget()
        scroll.setWidget(inner)
        box = QVBoxLayout(inner)
        box.setContentsMargins(12, 24, 12, 20)
        box.setSpacing(4)

        icon_path = resource_dir() / "icon.png"
        if icon_path.exists():
            pic = QLabel()
            pic.setAlignment(Qt.AlignCenter)
            pic.setPixmap(rounded_icon_pixmap(88, 26))
            box.addWidget(pic)
            box.addSpacing(18)

        def row(icon, text, key):
            btn = make_drawer_row(icon, text, lambda: self._cb[key]())
            box.addWidget(btn)
            return btn

        row("taste", "سلیقه‌ی من", "taste")
        row("mood", "حال‌وهوا", "mood")
        row("restore", "بازگردانی از بکاپ", "restore")
        self.theme_check = QCheckBox()
        self.theme_check.toggled.connect(
            lambda v: self._cb["theme"](v))
        box.addWidget(make_toggle_row("theme", "تم روشن", self.theme_check))
        row("settings", "تنظیمات", "settings")

        divider = QFrame()
        divider.setFrameShape(QFrame.HLine)
        divider.setStyleSheet(
            "background: rgba(232,179,75,0.30); max-height: 1px;")
        box.addSpacing(10)
        box.addWidget(divider)
        box.addSpacing(10)

        row("update", "بررسی به‌روزرسانی", "update")
        row("support", "پشتیبانی", "support")
        row("share", "اشتراک‌گذاری برنامه", "share")
        row("privacy", "حریم خصوصی", "privacy")
        row("donate", "حمایت از سازنده", "donate")
        box.addWidget(make_drawer_row(
            "github", "GitHub", lambda: self._cb["github"]()))
        self._version = QWidget()
        self._version.setLayoutDirection(Qt.RightToLeft)
        version_lay = _drawer_row_layout(
            "info", f"نسخه {fa_num(APP_VERSION)}")
        version_lay.setContentsMargins(14, 10, 14, 10)
        self._version.setLayout(version_lay)
        box.addWidget(self._version)
        box.addStretch(1)
        self.set_theme(LIGHT)

    def sizeHint(self):
        # عرض ثابت سایدبار؛ بستن با maximumWidth انجام می‌شود
        return QSize(self._full_width, super().sizeHint().height())

    def toggle(self):
        """سایدبار ثابت است؛ سه‌خط آن را با لغزش پنهان/آشکار می‌کند.
        کلیک تند: انیمیشن قبلی از عرض فعلی به سمت هدف جدید برمی‌گردد."""
        self._open = not self._open
        target = self._full_width if self._open else 0
        self._slide.stop()
        current = self.maximumWidth()
        if self._open:
            self.setVisible(True)
        distance = abs(target - current)
        if distance < 2:
            self.setMaximumWidth(target)
            self.setVisible(self._open)
            return self._open
        self._slide.setDuration(
            max(90, int(320 * distance / self._full_width)))
        self._slide.setStartValue(current)
        self._slide.setEndValue(target)
        self._slide.start()
        return self._open

    def _slide_finished(self):
        if not self._open:
            self.setVisible(False)

    def set_theme(self, light):
        self.setStyleSheet(
            "#settingsPanel { background: %s;"
            " border-left: 1px solid rgba(255,122,26,0.35); }"
            % ("qlineargradient(x1:0,y1:0,x2:0,y2:1,"
               " stop:0 #fffaf3, stop:1 #f7efe6)" if light else
               "qlineargradient(x1:0,y1:0,x2:0,y2:1,"
               " stop:0 #1e1218, stop:1 #120b0f)"))
        for lab in self._version.findChildren(QLabel):
            lab.setStyleSheet(
                f"color: {muted_color()}; font-size: 13.5px;")
        if self.theme_check.isChecked() != light:
            self.theme_check.blockSignals(True)
            self.theme_check.setChecked(light)
            self.theme_check.blockSignals(False)


class TasteWorker(QThread):
    done = Signal(dict, list)  # آمار سلیقه، آهنگ‌های اصلاح‌شده
    progress = Signal(int, int)

    def __init__(self, folders, online):
        super().__init__()
        self.folders = list(folders)
        self.online = online
        self._cancelled = False

    def cancel(self):
        self._cancelled = True

    def _progress(self, done, total):
        if self._cancelled:
            raise InterruptedError
        self.progress.emit(done, total)

    def run(self):
        try:
            # شناسایی فقط در حافظه؛ فایل‌ها دست نمی‌خورند.
            searcher = engine.Searcher(BASE / "search_cache.json",
                                       online=self.online)
            songs = engine.read_taste_songs(
                self.folders, searcher=searcher,
                progress=self._progress)
        except Exception:
            songs = []
        self.done.emit(engine.compute_taste(songs), songs)


class MoodRowFrame(QFrame):
    """ردیف کلیک‌پذیر آهنگ در صفحه‌ی حال‌وهوا."""
    clicked = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self.setObjectName("moodRow")
        self.setCursor(Qt.PointingHandCursor)

    def mousePressEvent(self, event):
        if event.button() == Qt.LeftButton:
            self.clicked.emit()
            event.accept()
            return
        super().mousePressEvent(event)


class MoodWorker(QThread):
    """حال‌وهوا در نخ جدا: اول نتیجه‌ی کتابخانه‌ی خود کاربر فوری
    می‌آید (local_ready)، بعد کشف تازه‌ی Deezer (done).

    داده‌ی اصلاح‌شده از اسکن/سلیقه دوباره استفاده می‌شود و کتابخانه
    اسکن نمی‌شود؛ فقط اگر هیچ داده‌ای در حافظه نباشد، خواندن از
    read_taste_songs با کش جست‌وجوی موجود انجام می‌شود. به Deezer
    فقط اسم حداکثر ۵ خواننده‌ی برتر می‌رود.
    """
    progress = Signal(int, int)
    local_ready = Signal(dict)
    done = Signal(dict)

    def __init__(self, folders, mood, online, songs=None,
                 song_offset=0, artist_offset=0, bypass_cache=False):
        super().__init__()
        self.folders = list(folders)
        self.mood = mood
        self.online = online
        self.songs = songs
        self.song_offset = song_offset
        self.artist_offset = artist_offset
        self.bypass_cache = bypass_cache
        self._cancelled = False

    def cancel(self):
        self._cancelled = True

    def _progress(self, done, total):
        if self._cancelled:
            raise InterruptedError
        self.progress.emit(done, total)

    @staticmethod
    def _fetch_image_cached(url):
        """عکس (کاور/پروفایل خواننده) با کش دیسکی هفت‌روزه؛ خطا یا
        داده‌ی غیرعکس یعنی None و کاشی حرف اول نشان داده می‌شود."""
        if not url:
            return None
        cache_dir = BASE / "mood_image_cache"
        key = hashlib.sha1(url.encode("utf-8")).hexdigest()
        cached = cache_dir / key
        try:
            if cached.exists() and \
                    time.time() - cached.stat().st_mtime < 7 * 86400:
                data = cached.read_bytes()
                if data[:3] == b"\xff\xd8\xff" or \
                        data[:8] == b"\x89PNG\r\n\x1a\n":
                    return data
        except Exception:
            pass
        try:
            req = urllib.request.Request(
                url, headers={"User-Agent": f"TagNava/{APP_VERSION}"})
            with urllib.request.urlopen(req, timeout=5) as resp:
                data = resp.read()
            if not (data[:3] == b"\xff\xd8\xff" or
                    data[:8] == b"\x89PNG\r\n\x1a\n"):
                return None
            try:
                cache_dir.mkdir(parents=True, exist_ok=True)
                tmp = cached.with_name(f"{key}.{os.getpid()}.tmp")
                tmp.write_bytes(data)
                os.replace(tmp, cached)
            except Exception:
                pass  # کش نباید عکس را بشکند
            return data
        except Exception:
            return None

    def _image_rows(self, items, url_key):
        """عکس چند ردیف موازی (تایم‌اوت کوتاه) با کش دیسکی."""
        from concurrent.futures import ThreadPoolExecutor
        if not items:
            return []
        with ThreadPoolExecutor(max_workers=min(8, len(items))) as pool:
            datas = list(pool.map(
                lambda item: self._fetch_image_cached(
                    item.get(url_key) or ""), items))
        return [{**item, "cover_data": data}
                for item, data in zip(items, datas)]

    def _discovery_rows(self, tracks):
        return self._image_rows(tracks, "cover")

    def run(self):
        songs = self.songs
        try:
            if songs is None:
                # هیچ داده‌ی اسکن/سلیقه‌ای در حافظه نیست: خواندن با
                # کش جست‌وجوی موجود (شناسایی تازه فقط برای کش‌نشده‌ها)
                searcher = engine.Searcher(
                    BASE / "search_cache.json", online=self.online)
                songs = engine.read_taste_songs(
                    self.folders, searcher=searcher,
                    progress=self._progress)
            engine.fill_song_lyrics(songs)
        except InterruptedError:
            return
        except Exception:
            songs = songs or []
        if self._cancelled:
            return
        result = {"mood": self.mood, "local": [], "local_artists": [],
                  "discoveries": [], "related_artists": [],
                  "online": self.online, "loading_online": self.online,
                  "songs": songs, "error": ""}
        # بخش محلی همین حالا نشان داده می‌شود؛ آنلاین بعدش می‌رسد
        self.local_ready.emit(dict(result))
        if not self.online or self._cancelled:
            result["loading_online"] = False
            if not self._cancelled:
                self.done.emit(result)
            return
        try:
            seeds = engine.top_mood_artists(songs, self.mood, limit=5)
            found = engine.fetch_mood_discoveries(
                seeds, songs, self.mood,
                cache_file=BASE / "mood_cache.json", online=True,
                offset=self.song_offset, bypass_cache=self.bypass_cache,
                artist_offset=self.artist_offset)
            result["discoveries"] = self._discovery_rows(
                found.get("tracks") or [])
            related = []
            for item in found.get("related_artists") or []:
                related.append(item if isinstance(item, dict)
                               else {"name": item, "picture": ""})
            result["related_artists"] = self._image_rows(
                related, "picture")
        except Exception:
            result["error"] = "کشف تازه نشد؛ اتصال اینترنت را چک کن."
        result["loading_online"] = False
        if not self._cancelled:
            self.done.emit(result)


class UpdateWorker(QThread):
    done = Signal(str, str, str)  # عنوان، متن، لینک ریلیز (خالی یعنی هیچ)

    def run(self):
        try:
            req = urllib.request.Request(
                "https://api.github.com/repos/iGhermezi/tagnava"
                "/releases/latest",
                headers={"User-Agent": f"TagNava/{APP_VERSION}"})
            with urllib.request.urlopen(req, timeout=10) as res:
                data = json.loads(res.read().decode("utf-8"))
            tag = str(data.get("tag_name") or "")
            url = str(data.get("html_url") or f"{REPO_URL}/releases")
            latest = tag.lstrip("v")

            def parts(v):
                return [int(re.sub(r"\D", "", x) or 0)
                        for x in v.split(".")]

            a, b = parts(latest), parts(APP_VERSION)
            a += [0] * (3 - len(a))
            b += [0] * (3 - len(b))
            if latest and a[:3] > b[:3]:
                self.done.emit(
                    "نسخه‌ی جدید هست",
                    f"نسخه‌ی {fa_num(latest)} منتشر شده.", url)
            else:
                self.done.emit(
                    "به‌روز هستی",
                    f"همین نسخه‌ی {fa_num(APP_VERSION)} آخرین نسخه است.",
                    "")
        except Exception:
            self.done.emit("بررسی نشد",
                           "اتصال اینترنت را چک کن و دوباره تلاش کن.",
                           "")


class MainWindow(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("TagNava")
        self.resize(1280, 800)
        self.setMinimumSize(960, 640)
        icon = app_icon()
        if icon is not None:
            self.setWindowIcon(icon)
        self.folders = []
        self.rows = []
        self.worker = None
        self.cover_worker = None
        self._threads = set()  # مرجع همه‌ی نخ‌های زنده تا پایانشان
        self.cover_cache = {}
        self.tile_labels = {}
        self.render_gen = 0
        self.stat_labels = {}
        self.cat_toggles = {}   # چک‌باکس انتخاب گروهی هر دسته
        self.row_checks = []    # چک‌باکس هر ردیف جدول (یا None)
        self.apply_worker = None
        self._taste_worker = None
        self._mood_worker = None
        self._update_worker = None
        # کش در حافظه: داده‌ی اصلاح‌شده‌ی اسکن/سلیقه و نتیجه‌ی
        # حال‌وهوا، تا صفحه بدون اسکن دوباره و فوری باز شود
        self._library_songs = None
        self._library_sig = None
        self._scan_sig = None
        self._mood_results = {}
        self._mood_selected = "all"
        self._mood_song_offset = 0
        self._mood_artist_offset = 0
        self._mood_generation = 0
        self._mood_consent_declined = False
        self.apply_queue = []       # ردیف‌های در حال اعمال
        self.queue_widgets = []     # ویجت هر ردیف صف
        self.apply_done_count = 0
        self.apply_completed = False  # دکمه‌ی بازگردانی فقط بعد از اعمال موفق
        self.applied_indices = set()  # ردیف‌های موفق؛ از لیست نتایج حذف می‌شوند
        self.done_restore_btn = None
        self.nav_restore_item = None
        self._stage_text = ""
        self._dot_tick = 0
        self._dot_timer = QTimer(self)
        self._dot_timer.setInterval(420)
        self._dot_timer.timeout.connect(self._tick_dots)

        root = AuroraWidget()
        self._root = root
        self.setCentralWidget(root)
        layout = QHBoxLayout(root)  # در RTL سایدبار سمت راست می‌نشیند
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        self.settings_panel = SettingsPanel(root, {
            "taste": self._open_taste,
            "mood": self._open_mood,
            "restore": self.restore,
            "theme": lambda v: self.apply_theme(v, save=True),
            "settings": self._open_settings,
            "update": self._check_update,
            "support": self._open_support,
            "share": self._share_app,
            "privacy": lambda: QDesktopServices.openUrl(
                QUrl(f"{REPO_URL}/blob/main/PRIVACY.md")),
            "donate": self._open_donate,
            "github": lambda: QDesktopServices.openUrl(QUrl(REPO_URL)),
        })
        layout.addWidget(self.settings_panel)
        layout.addWidget(self._main(), 1)
        # سه‌خط چسبیده به گوشه‌ی بالای سمت سایدبار (راست در RTL)؛
        # سایدبار ثابت را پنهان/آشکار می‌کند و هنگام پنهان‌بودن هم
        # همان گوشه می‌ماند تا دوباره بازش کند.
        self.gear_btn = GearButton(44, root)
        self._place_hamburger()
        self.gear_btn.clicked.connect(self._toggle_sidebar)
        saved = QSettings("iGhermezi", "TagNava").value(
            "theme/light", False, type=bool)
        if saved:
            self.apply_theme(True)
        _qs = QSettings("iGhermezi", "TagNava")
        self.online_search = _qs.value(
            "privacy/online_search", True, type=bool)
        # v2: از ۱٫۴٫۰ اسم خواننده برای پیشنهاد حال‌وهوا به Deezer
        # هم می‌رود؛ پذیرش قدیمی آن را پوشش نمی‌دهد و دوباره پرسیده
        # می‌شود.
        self._disclosure_accepted = _qs.value(
            "privacy/disclosure_accepted_v2", False, type=bool)
        self._clock = AnimationClock.instance()
        self._clock.set_mode("idle")
        self._clock.start()

    @property
    def folder(self):
        return self.folders[0] if self.folders else ""

    @folder.setter
    def folder(self, value):
        self.folders = [value] if value else []

    def apply_theme(self, light, save=False):
        global LIGHT
        LIGHT = bool(light)
        app = QApplication.instance()
        if app is not None:
            app.setStyleSheet(make_style(LIGHT))
        if save:
            QSettings("iGhermezi", "TagNava").setValue(
                "theme/light", LIGHT)
        self.settings_panel.set_theme(LIGHT)
        self.empty_title.setStyleSheet(
            f"font-size: 23px; font-weight: 800; color: {text_color()};")
        self._root._base_cache = None
        for w in self.findChildren(QWidget):
            w.update()
        self.update()

    def showEvent(self, event):
        super().showEvent(event)
        AnimationClock.instance().start()
        self._place_hamburger()
        self._apply_responsive()

    def resizeEvent(self, event):
        super().resizeEvent(event)
        self._place_hamburger()
        self._apply_responsive()

    def _place_hamburger(self):
        """سه‌خط همیشه گوشه‌ی بالای راست (سمت سایدبار) می‌ماند."""
        if hasattr(self, "gear_btn"):
            self.gear_btn.move(
                max(0, self._root.width() - self.gear_btn.width()), 0)
            self.gear_btn.raise_()

    def _toggle_sidebar(self):
        is_open = self.settings_panel.toggle()
        self.gear_btn.set_open(is_open)
        self._place_hamburger()

    def _apply_responsive(self):
        """عرض کم: حاشیه و تیتر کوچک‌تر، ستون‌های جدول متناسب با جا."""
        w = self.width()
        if hasattr(self, "_main_box"):
            m = 14 if w < 1150 else 22 if w < 1400 else 30
            self._main_box.setContentsMargins(m, 20, m, 18)
            self._main_box.setSpacing(12 if w < 1150 else 16 if w < 1400
                                      else 20)
        if hasattr(self, "hero_title"):
            size = 25 if w < 1100 else 29 if w < 1400 else 38
            self.hero_title.setStyleSheet(
                f"font-size: {size}px; font-weight: 800;")
        if hasattr(self, "hero_eq"):
            self.hero_eq.setVisible(w >= 1080)
        if hasattr(self, "_stats_layout"):
            self._stats_layout.invalidate()
            self.hero_card.updateGeometry()
        if hasattr(self, "table"):
            avail = self.table.viewport().width()
            if avail > 300:
                rest = avail - 44 - 140
                self.table.setColumnWidth(1, int(rest * 0.40))
                self.table.setColumnWidth(3, int(rest * 0.27))
                self.table.setColumnWidth(
                    4, rest - int(rest * 0.40) - int(rest * 0.27))

    def hideEvent(self, event):
        # پنجره پنهان = انیمیشن‌ها می‌خوابند تا CPU بی‌خودی مصرف نشود
        AnimationClock.instance().pause()
        super().hideEvent(event)

    def _start(self, worker):
        """نخ را نگه می‌دارد تا تمام شود؛ جایگزینی مرجع قبلی آن را
        وسط کار نابود نمی‌کند (QThread: Destroyed while running)."""
        self._threads.add(worker)

        def _cleanup(w=worker):
            self._threads.discard(w)
            for attr in ("worker", "cover_worker", "apply_worker",
                         "_taste_worker", "_mood_worker",
                         "_update_worker"):
                if getattr(self, attr, None) is w:
                    setattr(self, attr, None)
            w.deleteLater()

        worker.finished.connect(_cleanup)
        worker.start()
        return worker

    def closeEvent(self, event):
        # بستن پنجره وسط اسکن/اعمال/سلیقه: اول لغو تعاونی، بعد صبر
        # تا نخ‌ها واقعاً تمام شوند؛ فایل نیمه‌کاره نمی‌ماند.
        for worker in list(self._threads):
            cancel = getattr(worker, "cancel", None)
            if cancel is not None:
                cancel()
        for worker in list(self._threads):
            if _worker_running(worker):
                worker.wait()
        self._threads.clear()
        super().closeEvent(event)

    def _show_page(self, page):
        """تعویض صفحه با محو نرم، به‌جای پرش ناگهانی."""
        if self.stack.currentWidget() is page:
            return
        self.stack.setCurrentWidget(page)
        fade_in(page)

    # ---------------------------------------------------------------- main
    def _main(self):
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        self._main_box = box
        box.setContentsMargins(28, 26, 28, 22)
        box.setSpacing(18)
        self.hero_card = self._hero()
        box.addWidget(self.hero_card)
        self.summary_panel = self._summary_panel()
        self.summary_panel.setVisible(False)
        box.addWidget(self.summary_panel)
        box.addWidget(self._results_card(), 1)
        self.actions_row = QWidget()
        actions_layout = QVBoxLayout(self.actions_row)
        actions_layout.setContentsMargins(0, 0, 0, 0)
        actions_layout.addLayout(self._actions())
        box.addWidget(self.actions_row)
        return wrap

    def _summary_panel(self):
        """خلاصه‌ی تغییرات بعد از اسکن: چه چیزی، برای چند آهنگ، چه می‌شود."""
        card = PanelFrame(radius=24)
        box = QHBoxLayout(card)
        box.setContentsMargins(22, 12, 22, 12)
        box.setSpacing(12)

        head = QVBoxLayout()
        head.setSpacing(0)
        title = QLabel("خلاصه‌ی تغییرات")
        title.setObjectName("sumTitle")
        head.addWidget(title)
        self.sum_selected = QLabel("۰")
        self.sum_selected.setObjectName("sumBig")
        head.addWidget(self.sum_selected)
        lab = QLabel("آهنگ انتخاب شده")
        lab.setObjectName("sumLab")
        head.addWidget(lab)
        box.addLayout(head)

        self.sum_groups = {}
        self.sum_group_frames = {}
        groups = [
            ("official", "#3ecf8e", "تگ رسمی + کاور + متن"),
            ("cleaned", "#6cb2f5", "فقط تمیزکردن واترمارک"),
            ("duplicates", STATUS_COLORS["duplicate"],
             "تکراری‌ها: فایل حذف می‌شود"),
            ("untouched", "#a39e98", "دست‌نخورده می‌ماند"),
        ]
        for key, color, title_text in groups:
            frame = QFrame()
            frame.setObjectName("groupCard")
            inner = QVBoxLayout(frame)
            inner.setContentsMargins(14, 8, 14, 8)
            inner.setSpacing(3)
            top = QHBoxLayout()
            top.setSpacing(7)
            top.addWidget(GlowDot(color, 15))
            t = QLabel(title_text)
            t.setObjectName("groupTitle")
            t.setWordWrap(True)
            top.addWidget(t, 1)
            top.addStretch(1)
            count = QLabel("۰")
            count.setStyleSheet(
                f"color: {color}; font-size: 20px; font-weight: 800;")
            top.addWidget(count)
            inner.addLayout(top)
            self.sum_groups[key] = count
            self.sum_group_frames[key] = frame
            if key == "duplicates":
                frame.setVisible(False)  # فقط با تیک حذف تکراری‌ها
            box.addWidget(frame, 1)

        return card

    def _duplicate_delete_rows(self):
        if not getattr(self, "dup_toggle", None) \
                or not self.dup_toggle.isChecked():
            return []
        return [dict(r, _idx=i, _delete_duplicate=True)
                for i, r in enumerate(self.rows)
                if (r.get("duplicate") or {}).get("delete")]

    def _on_duplicates_toggled(self, checked):
        """تیک حذف تکراری‌ها: روشن = تشخیص و نشانه‌گذاری؛ خاموش = پاک."""
        if self.rows:
            if checked:
                engine.detect_duplicates(self.rows)
            else:
                engine.clear_duplicate_marks(self.rows)
            self.render_rows(self.rows)
        self.update_summary()

    def update_summary(self):
        """شمارش‌های پنل خلاصه را از روی انتخاب‌های فعلی تازه می‌کند."""
        selected = self._selected_rows() if self.rows else []
        official = sum(1 for r in selected if r["status"] != "cleaned")
        cleaned = sum(1 for r in selected if r["status"] == "cleaned")
        dup_delete = len(self._duplicate_delete_rows())
        untouched = len(self.rows) - len(selected) - dup_delete
        self.sum_selected.setText(fa_num(len(selected)))
        self.sum_groups["official"].setText(fa_num(official))
        self.sum_groups["cleaned"].setText(fa_num(cleaned))
        self.sum_groups["duplicates"].setText(fa_num(dup_delete))
        self.sum_groups["untouched"].setText(fa_num(max(untouched, 0)))
        dup_on = bool(getattr(self, "dup_toggle", None)
                      and self.dup_toggle.isChecked())
        self.sum_group_frames["duplicates"].setVisible(dup_on)
        self.dup_count_label.setText(
            fa_num(dup_delete) if self.rows and dup_on else "—")
        if not _worker_running(self.apply_worker):
            self.apply_btn.setEnabled(bool(selected) or bool(dup_delete))
        self._refresh_categories()

    # ------------------------------------------- انتخاب گروهی دسته‌ها
    def _category_rows(self, status):
        return [i for i, r in enumerate(self.rows)
                if r["status"] == status and self.row_checks[i] is not None
                and not (r.get("duplicate") or {}).get("delete")]

    def _toggle_category(self, status):
        """همه‌ی آهنگ‌های دسته را انتخاب می‌کند؛ اگر همه انتخاب‌اند، برمی‌دارد."""
        idxs = self._category_rows(status)
        if not idxs:
            return
        target = not all(self.row_checks[i].isChecked() for i in idxs)
        for i in idxs:
            chk = self.row_checks[i]
            chk.blockSignals(True)
            chk.setChecked(target)
            chk.blockSignals(False)
        self.update_summary()

    def _refresh_categories(self):
        """شمارش انتخاب‌شده/کل و حالت تیک هر دسته را با جدول همگام می‌کند."""
        applying = _worker_running(self.apply_worker)
        for status, num in self.stat_labels.items():
            total = sum(1 for r in self.rows if r["status"] == status)
            if status in ("unknown", "mix-skip", "done"):
                num.setText(fa_num(total) if self.rows else "—")
                continue
            idxs = self._category_rows(status)
            chosen = sum(1 for i in idxs if self.row_checks[i].isChecked())
            num.setText(f"{fa_num(chosen)}/{fa_num(total)}"
                        if self.rows else "—")
            toggle = self.cat_toggles.get(status)
            if toggle is None:
                continue
            toggle.blockSignals(True)
            if idxs and chosen == len(idxs):
                toggle.setCheckState(Qt.Checked)
            elif chosen:
                toggle.setCheckState(Qt.PartiallyChecked)
            else:
                toggle.setCheckState(Qt.Unchecked)
            toggle.blockSignals(False)
            toggle.setEnabled(bool(idxs) and not applying)


    def _hero(self):
        card = PanelFrame(radius=24)
        box = QVBoxLayout(card)
        box.setContentsMargins(24, 14, 24, 12)
        box.setSpacing(6)
        title_row = QHBoxLayout()
        title_row.setSpacing(16)
        title = QLabel("تگ، کاور و متن آهنگ‌ها را مرتب کن")
        title.setObjectName("heroTitle")
        self.hero_title = title
        title_row.addWidget(title)
        title_row.addStretch(1)
        self.hero_eq = EqualizerWidget(58, 32)
        title_row.addWidget(self.hero_eq, alignment=Qt.AlignVCenter)
        box.addLayout(title_row)
        sub = QLabel("پوشه‌ی آهنگ‌ها را انتخاب کن؛ اسم، کاور و متن رسمی هر "
                     "آهنگ پیدا و روی فایل نوشته می‌شود.")
        sub.setObjectName("heroSub")
        self.hero_sub = sub
        box.addWidget(sub)
        box.addSpacing(6)

        row = QHBoxLayout()
        row.setSpacing(10)
        self.folder_edit = QLineEdit()
        self.folder_edit.setPlaceholderText(r"C:\Users\...\Music")
        self.folder_edit.setLayoutDirection(Qt.LeftToRight)
        self.folder_edit.setAlignment(Qt.AlignLeft)
        self.folder_edit.returnPressed.connect(self._add_typed_folder)
        pick_btn = QPushButton("افزودن پوشه")
        pick_btn.clicked.connect(self.pick_folder)
        self.scan_btn = QPushButton("اسکن و شناسایی")
        self.scan_btn.setObjectName("primary")
        self.scan_btn.clicked.connect(self.start_scan)
        row.addWidget(self.folder_edit, 1)
        row.addWidget(pick_btn)
        row.addWidget(self.scan_btn)
        box.addLayout(row)
        self.folders_box = QVBoxLayout()
        self.folders_box.setSpacing(6)
        box.addLayout(self.folders_box)

        self.progress = ShimmerProgressBar()
        self.progress.setFixedHeight(10)
        self.progress.setVisible(False)
        box.addWidget(self.progress)
        self.phase = QLabel("")
        self.phase.setObjectName("phase")
        box.addWidget(self.phase)
        box.addLayout(self._stats_bar())
        box.addSpacing(2)
        box.addWidget(GradientRuleWidget())
        return card

    def _stats_bar(self):
        """شمارش دسته‌ها روی صفحه‌ی اصلی، زیر خط پیشرفت اسکن؛ زنده به‌روز می‌شود."""
        row = FlowLayout(spacing=8)
        self._stats_layout = row
        for status, label in LABELS.items():
            chip = ClickableFrame()
            chip.setObjectName("groupCard")
            h = QHBoxLayout(chip)
            h.setContentsMargins(9, 6, 9, 6)
            h.setSpacing(6)
            h.addWidget(GlowDot(STATUS_COLORS[status], 15))
            name = QLabel({"cleaned": "تمیزکردن"}.get(status, label))
            name.setObjectName("statLab")
            h.addWidget(name)
            num = QLabel("—")
            num.setStyleSheet(
                f"color: {STATUS_COLORS[status]}; font-size: 13px;"
                " font-weight: 800;")
            self.stat_labels[status] = num
            h.addWidget(num)
            if status not in ("unknown", "mix-skip", "done"):
                toggle = QCheckBox()
                toggle.setTristate(True)
                toggle.setEnabled(False)
                toggle.clicked.connect(
                    lambda _c=False, st=status: self._toggle_category(st))
                self.cat_toggles[status] = toggle
                chip._check = toggle
                chip.setCursor(Qt.PointingHandCursor)
                h.addWidget(toggle)
            for w in chip.findChildren(QWidget):
                if not isinstance(w, QCheckBox):
                    w.setAttribute(Qt.WA_TransparentForMouseEvents)
            row.addWidget(chip)
        chip = ClickableFrame()
        chip.setObjectName("groupCard")
        h = QHBoxLayout(chip)
        h.setContentsMargins(9, 6, 9, 6)
        h.setSpacing(6)
        h.addWidget(GlowDot(STATUS_COLORS["duplicate"], 15))
        dup_name = QLabel("تکراری‌ها")
        dup_name.setObjectName("statLab")
        h.addWidget(dup_name)
        self.dup_count_label = QLabel("—")
        self.dup_count_label.setStyleSheet(
            f"color: {STATUS_COLORS['duplicate']}; font-size: 13px;"
            " font-weight: 800;")
        h.addWidget(self.dup_count_label)
        self.dup_toggle = QCheckBox()
        self.dup_toggle.setChecked(False)  # پیش‌فرض خاموش
        self.dup_toggle.toggled.connect(self._on_duplicates_toggled)
        chip._check = self.dup_toggle
        chip.setCursor(Qt.PointingHandCursor)
        h.addWidget(self.dup_toggle)
        for w in chip.findChildren(QWidget):
            if not isinstance(w, QCheckBox):
                w.setAttribute(Qt.WA_TransparentForMouseEvents)
        row.addWidget(chip)
        return row

    def _results_card(self):
        card = PanelFrame(radius=24)
        box = QVBoxLayout(card)
        box.setContentsMargins(14, 8, 14, 12)
        box.setSpacing(0)

        self.stack = QStackedWidget()
        self.stack.setMinimumHeight(150)
        self.empty_page = self._empty_state()
        self.stack.addWidget(self.empty_page)

        self.table = QTableWidget(0, 5)
        self.table.setMinimumHeight(150)
        self.table.setHorizontalHeaderLabels(
            ["", "فایل", "وضعیت", "تگ فعلی", "پیشنهاد"])
        self.table.setSelectionMode(QTableWidget.NoSelection)
        self.table.setEditTriggers(QTableWidget.NoEditTriggers)
        self.table.setFocusPolicy(Qt.NoFocus)
        self.table.setAlternatingRowColors(True)
        self.table.verticalHeader().setVisible(False)
        self.table.horizontalHeader().setHighlightSections(False)
        header = self.table.horizontalHeader()
        header.setSectionResizeMode(0, QHeaderView.Fixed)
        header.setSectionResizeMode(2, QHeaderView.Fixed)
        for col in (1, 3, 4):
            header.setSectionResizeMode(col, QHeaderView.Interactive)
        header.setStretchLastSection(False)
        self.table.setTextElideMode(Qt.ElideRight)
        self.table.setWordWrap(True)
        self.table.setColumnWidth(0, 44)
        self.table.setColumnWidth(2, 140)
        self.stack.addWidget(self.table)
        self.applying_page = self._applying_page()
        self.stack.addWidget(self.applying_page)
        self.done_page = self._done_page()
        self.stack.addWidget(self.done_page)
        self.taste_page = self._taste_page()
        self.stack.addWidget(self.taste_page)
        self.mood_page = self._mood_page()
        self.stack.addWidget(self.mood_page)
        self.settings_page = self._settings_page()
        self.stack.addWidget(self.settings_page)

        box.addWidget(self.stack)
        return card

    def _applying_page(self):
        """صفحه‌ی پیشرفت زنده: درصد بزرگ، آهنگ فعلی و صف آهنگ‌ها."""
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        box.setContentsMargins(18, 16, 18, 14)
        box.setSpacing(14)

        top = QHBoxLayout()
        top.setSpacing(22)
        self.percent_label = QLabel("۰٪")
        self.percent_label.setObjectName("percent")
        top.addWidget(self.percent_label)
        texts = QVBoxLayout()
        texts.setSpacing(5)
        title = QLabel("در حال اعمال تغییرات")
        title.setObjectName("applyTitle")
        texts.addWidget(title)
        self.apply_counts = QLabel("")
        self.apply_counts.setObjectName("applyCounts")
        texts.addWidget(self.apply_counts)
        self.apply_bar = ShimmerProgressBar()
        self.apply_bar.setRange(0, 100)
        self.apply_bar.setValue(0)
        self.apply_bar.setFixedHeight(14)
        texts.addWidget(self.apply_bar)
        top.addLayout(texts, 1)
        box.addLayout(top)

        current = QFrame()
        current.setObjectName("currentCard")
        crow = QHBoxLayout(current)
        crow.setContentsMargins(18, 14, 18, 14)
        crow.setSpacing(16)
        self.current_tile = QLabel()
        self.current_tile.setFixedSize(72, 72)
        crow.addWidget(self.current_tile)
        ctexts = QVBoxLayout()
        ctexts.setSpacing(3)
        self.current_name = QLabel("")
        self.current_name.setObjectName("currentName")
        ctexts.addWidget(self.current_name)
        self.current_file = QLabel("")
        self.current_file.setObjectName("sumLab")
        ctexts.addWidget(self.current_file)
        self.current_stage = QLabel("")
        self.current_stage.setObjectName("currentStage")
        ctexts.addWidget(self.current_stage)
        crow.addLayout(ctexts, 1)
        self.current_eq = EqualizerWidget(54, 34)
        crow.addWidget(self.current_eq, alignment=Qt.AlignVCenter)
        self.current_pill_holder = QHBoxLayout()
        crow.addLayout(self.current_pill_holder)
        box.addWidget(current)

        self.queue_list = QListWidget()
        self.queue_list.setSpacing(4)
        box.addWidget(self.queue_list, 1)

        bottom = QHBoxLayout()
        bottom.addStretch(1)
        self.cancel_btn = QPushButton("لغو ادامه‌ی تغییرات")
        self.cancel_btn.setObjectName("danger")
        self.cancel_btn.clicked.connect(self._cancel_apply)
        bottom.addWidget(self.cancel_btn)
        box.addLayout(bottom)
        return wrap

    def _done_page(self):
        """صفحه‌ی پایان: خلاصه‌ی انجام‌شده/ناموفق و قدم‌های بعدی."""
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        box.setContentsMargins(28, 20, 28, 20)
        box.setSpacing(12)
        box.addStretch(1)

        check_row = QHBoxLayout()
        check_row.addStretch(1)
        self.done_check = QLabel("✓")
        self.done_check.setObjectName("doneCheck")
        self.done_check.setFixedSize(84, 84)
        self.done_check.setAlignment(Qt.AlignCenter)
        check_row.addWidget(self.done_check)
        check_row.addStretch(1)
        box.addLayout(check_row)

        self.done_title = QLabel("تغییرات انجام شد")
        self.done_title.setObjectName("doneTitle")
        self.done_title.setAlignment(Qt.AlignCenter)
        box.addWidget(self.done_title)
        self.done_sub = QLabel("")
        self.done_sub.setObjectName("doneSub")
        self.done_sub.setAlignment(Qt.AlignCenter)
        self.done_sub.setWordWrap(True)
        box.addWidget(self.done_sub)
        self.done_errors = QLabel("")
        self.done_errors.setAlignment(Qt.AlignCenter)
        self.done_errors.setWordWrap(True)
        self.done_errors.setStyleSheet("color: #fb7a93; font-size: 12.5px;")
        box.addWidget(self.done_errors)

        buttons = QHBoxLayout()
        buttons.setSpacing(10)
        buttons.addStretch(1)
        back_btn = QPushButton("نمایش نتایج")
        back_btn.setObjectName("primary")
        # پوشه‌ی آهنگ‌ها باز می‌شود و برنامه روی همین صفحه‌ی پایان می‌ماند
        back_btn.clicked.connect(self._open_results_folder)
        self.done_results_btn = back_btn
        restore_btn = QPushButton("بازگردانی به حالت قبل")
        restore_btn.clicked.connect(lambda: self.restore(from_finish=True))
        self.done_restore_btn = restore_btn
        finish_btn = QPushButton("پایان کار")
        finish_btn.clicked.connect(self._finish_work)
        self.done_finish_btn = finish_btn
        for btn in (back_btn, restore_btn, finish_btn):
            buttons.addWidget(btn)
        buttons.addStretch(1)
        box.addLayout(buttons)
        box.addStretch(1)
        return wrap

    def _empty_state(self):
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        box.setAlignment(Qt.AlignCenter)
        box.setSpacing(18)
        spin_row = QHBoxLayout()
        spin_row.addStretch(1)
        self.center_spinner = SpinnerWidget(96)
        self.center_spinner.setVisible(False)
        spin_row.addWidget(self.center_spinner)
        spin_row.addStretch(1)
        box.addLayout(spin_row)
        self.empty_title = QLabel("هنوز اسکنی انجام نشده")
        self.empty_title.setAlignment(Qt.AlignCenter)
        self.empty_title.setStyleSheet(
            f"font-size: 23px; font-weight: 800; color: {text_color()};")
        box.addWidget(self.empty_title)
        # نشان امضای برنامه: تگ طلایی متحرک (AnimationClock).
        emblem_row = QHBoxLayout()
        emblem_row.addStretch(1)
        self.empty_emblem = TagEmblemWidget(196)
        emblem_row.addWidget(self.empty_emblem)
        emblem_row.addStretch(1)
        box.addLayout(emblem_row)
        return wrap

    def _actions(self):
        row = QHBoxLayout()
        row.setSpacing(10)
        self.apply_btn = QPushButton("شروع تغییرات")
        self.apply_btn.setObjectName("primary")
        self.apply_btn.clicked.connect(self.apply_selected)
        self.rename_btn = QPushButton("تغییر نام انتخاب‌شده‌ها")
        self.rename_btn.clicked.connect(self.rename_selected)
        self.restore_btn = QPushButton("بازگردانی از بکاپ")
        self.restore_btn.clicked.connect(self.restore)
        self.restore_btn.setVisible(False)  # فقط بعد از اتمام اعمال می‌آید
        for btn in (self.apply_btn, self.rename_btn, self.restore_btn):
            btn.setEnabled(False)
            row.addWidget(btn)
        row.addStretch(1)
        return row

    def _backup_exists(self):
        return any(engine.has_backup(f) for f in self.folders)

    def _refresh_restore_visibility(self):
        """بازگردانی فقط وقتی اسکن و اعمال کامل تمام شده دیده می‌شود
        (یا بکاپ جلسه‌ی قبل برای همین پوشه واقعاً روی دیسک هست)."""
        visible = self.apply_completed or self._backup_exists()
        for widget in (getattr(self, "restore_btn", None),
                       self.nav_restore_item):
            if widget is not None:
                widget.setVisible(visible)

    # ------------------------------------------------------------- actions
    def pick_folder(self):
        # انتخاب‌گر native ویندوز (محدودیت ویندوز: فایل آهنگ نشان نمی‌دهد؛
        # بعد از انتخاب، چیپ پوشه و لیست اسکن در برنامه دیده می‌شود).
        folder = QFileDialog.getExistingDirectory(
            self, "پوشه‌ی موزیک را انتخاب کن", self.folder or "",
            QFileDialog.ShowDirsOnly)
        if folder:
            self._add_folder(folder)

    # ------------------------------------------------- چند پوشه + سلیقه
    def _add_typed_folder(self):
        text = self.folder_edit.text().strip()
        if text:
            self._add_folder(text)
            self.folder_edit.clear()

    def _add_folder(self, folder):
        folder = str(Path(folder))
        if folder in self.folders:
            return
        if not Path(folder).is_dir():
            self._message("پوشه پیدا نشد؛ اول پوشه‌ی موزیک را انتخاب کن.")
            return
        self.folders.append(folder)
        self._invalidate_library_cache()
        self._refresh_folders_ui()
        self._refresh_restore_visibility()

    def _remove_folder(self, folder):
        if folder in self.folders:
            self.folders.remove(folder)
            self._invalidate_library_cache()
            self._refresh_folders_ui()
            self._refresh_restore_visibility()

    def _refresh_folders_ui(self):
        while self.folders_box.count():
            item = self.folders_box.takeAt(0)
            widget = item.widget()
            if widget:
                widget.hide()
                widget.setParent(None)
                widget.deleteLater()
        for folder in self.folders:
            chip = QFrame()
            chip.setObjectName("folderChip")
            h = QHBoxLayout(chip)
            h.setContentsMargins(12, 5, 8, 5)
            h.setSpacing(8)
            lab = QLabel(folder)
            lab.setObjectName("folderPath")
            lab.setLayoutDirection(Qt.LeftToRight)
            lab.setAlignment(Qt.AlignLeft | Qt.AlignVCenter)
            h.addWidget(lab, 1)
            x = QPushButton("×")
            x.setObjectName("chipX")
            x.setCursor(Qt.PointingHandCursor)
            x.clicked.connect(
                lambda _c=False, f=folder: self._remove_folder(f))
            h.addWidget(x)
            self.folders_box.addWidget(chip)

    def _share_app(self):
        QApplication.clipboard().setText(f"{REPO_URL}/releases")
        self._message("لینک دانلود کپی شد.")

    def _open_support(self):
        """پشتیبانی: ایمیل را نشان بده و کپی کن؛ mailto فقط انتخاب دوم است.

        روی ویندوزی که برنامه‌ی ایمیل ندارد، mailto یک تب خالی مرورگر باز
        می‌کرد و هیچ اتفاقی نمی‌افتاد؛ پس اول ایمیل دیده و کپی می‌شود.
        """
        QApplication.clipboard().setText(SUPPORT_EMAIL)
        dlg = QDialog(self)
        dlg.setWindowTitle("پشتیبانی")
        dlg.setMinimumWidth(380)
        box = QVBoxLayout(dlg)
        box.setContentsMargins(24, 20, 24, 20)
        box.setSpacing(10)
        title = QLabel("ایمیل پشتیبانی")
        title.setObjectName("settingsSection")
        title.setAlignment(Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
        box.addWidget(title)
        email = QLabel(SUPPORT_EMAIL)
        email.setObjectName("supportEmail")
        email.setLayoutDirection(Qt.LeftToRight)
        email.setAlignment(Qt.AlignCenter)
        email.setTextInteractionFlags(Qt.TextSelectableByMouse)
        box.addWidget(email)
        copied = QLabel("کپی شد")
        copied.setObjectName("supportCopied")
        copied.setAlignment(Qt.AlignCenter)
        box.addWidget(copied)
        buttons = QHBoxLayout()
        buttons.setSpacing(10)
        copy_btn = QPushButton("کپی ایمیل")
        copy_btn.setCursor(Qt.PointingHandCursor)
        copy_btn.clicked.connect(lambda: (
            QApplication.clipboard().setText(SUPPORT_EMAIL),
            copied.setText("کپی شد")))
        send_btn = QPushButton("ارسال ایمیل")
        send_btn.setObjectName("primary")
        send_btn.setCursor(Qt.PointingHandCursor)

        def _send():
            QDesktopServices.openUrl(QUrl(
                f"mailto:{SUPPORT_EMAIL}?subject="
                + urllib.parse.quote("پشتیبانی TagNava")))
            dlg.accept()

        send_btn.clicked.connect(_send)
        close_btn = QPushButton("بستن")
        close_btn.setCursor(Qt.PointingHandCursor)
        close_btn.clicked.connect(dlg.reject)
        buttons.addWidget(send_btn)
        buttons.addWidget(copy_btn)
        buttons.addWidget(close_btn)
        box.addLayout(buttons)
        dlg.exec()

    def _open_donate(self):
        """حمایت از سازنده: شماره کارت و نام، با دکمه‌ی کپی."""
        dlg = QDialog(self)
        dlg.setWindowTitle("حمایت از سازنده")
        dlg.setLayoutDirection(Qt.RightToLeft)
        dlg.setMinimumWidth(380)
        box = QVBoxLayout(dlg)
        box.setContentsMargins(24, 20, 24, 20)
        box.setSpacing(10)
        title = QLabel("شماره کارت")
        title.setObjectName("settingsSection")
        title.setAlignment(Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
        box.addWidget(title)
        card = QLabel(CARD_DISPLAY)
        card.setObjectName("supportEmail")
        card.setLayoutDirection(Qt.LeftToRight)
        card.setAlignment(Qt.AlignCenter)
        card.setTextInteractionFlags(Qt.TextSelectableByMouse)
        box.addWidget(card)
        name = QLabel(CARD_NAME)
        name.setAlignment(Qt.AlignCenter)
        box.addWidget(name)
        copied = QLabel("کپی شد")
        copied.setObjectName("supportCopied")
        copied.setAlignment(Qt.AlignCenter)
        copied.setVisible(False)
        box.addWidget(copied)
        buttons = QHBoxLayout()
        buttons.setSpacing(10)
        copy_btn = QPushButton("کپی شماره کارت")
        copy_btn.setObjectName("primary")
        copy_btn.setCursor(Qt.PointingHandCursor)

        def _copy():
            QApplication.clipboard().setText(CARD_NUMBER)
            copied.setVisible(True)

        copy_btn.clicked.connect(_copy)
        close_btn = QPushButton("بستن")
        close_btn.setCursor(Qt.PointingHandCursor)
        close_btn.clicked.connect(dlg.reject)
        buttons.addWidget(copy_btn)
        buttons.addWidget(close_btn)
        box.addLayout(buttons)
        dlg.exec()

    def _check_update(self):
        if _worker_running(getattr(self, "_update_worker", None)):
            return
        self._update_worker = UpdateWorker()
        self._update_worker.done.connect(self._on_update_checked)
        self._start(self._update_worker)

    def _on_update_checked(self, title, body, url):
        box = QMessageBox(self)
        box.setWindowTitle(title)
        box.setText(body)
        box.setMinimumWidth(340)
        close_btn = box.addButton("بستن", QMessageBox.RejectRole)
        download_btn = None
        if url:
            download_btn = box.addButton("دانلود",
                                         QMessageBox.AcceptRole)
        box.exec()
        if download_btn is not None \
                and box.clickedButton() is download_btn:
            QDesktopServices.openUrl(QUrl(url))

    def _settings_page(self):
        """تنظیمات داخل ناحیه‌ی اصلی؛ فقط بکاپ و جستجوی آنلاین.

        بقیه‌ی گزینه‌ها در سایدبار ثابت هستند و اینجا تکرار نمی‌شوند.
        """
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        box.setContentsMargins(26, 20, 26, 20)
        box.setSpacing(12)
        head = QHBoxLayout()
        title = QLabel("تنظیمات")
        title.setObjectName("tasteTitle")
        title.setAlignment(Qt.AlignRight | Qt.AlignVCenter)
        head.addWidget(title)
        head.addStretch(1)
        back = QPushButton("بازگشت")
        back.setFixedHeight(42)
        back.setCursor(Qt.PointingHandCursor)
        back.clicked.connect(self._back_from_taste)
        head.addWidget(back)
        box.addLayout(head)
        card = QFrame()
        card.setObjectName("groupCard")
        inner = QVBoxLayout(card)
        inner.setContentsMargins(12, 12, 12, 10)
        inner.setSpacing(2)
        lab = QLabel("ایمنی")
        lab.setObjectName("settingsSection")
        lab.setAlignment(Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
        lab.setContentsMargins(14, 2, 14, 6)
        inner.addWidget(lab)
        inner.addWidget(make_drawer_row(
            "restore", "بازگردانی از بکاپ", self.restore))
        box.addWidget(card)
        card2 = QFrame()
        card2.setObjectName("groupCard")
        inner2 = QVBoxLayout(card2)
        inner2.setContentsMargins(12, 12, 12, 10)
        inner2.setSpacing(2)
        lab2 = QLabel("حریم خصوصی")
        lab2.setObjectName("settingsSection")
        lab2.setAlignment(
            Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
        lab2.setContentsMargins(14, 2, 14, 6)
        inner2.addWidget(lab2)
        self.settings_online_check = QCheckBox()
        self.settings_online_check.toggled.connect(
            self._set_online_search)
        inner2.addWidget(make_toggle_row(
            "cloud", "جستجوی آنلاین", self.settings_online_check))
        box.addWidget(card2)
        box.addSpacing(10)
        box.addWidget(GradientRuleWidget(height=16))
        box.addStretch(1)
        return wrap

    def _open_settings(self):
        self.settings_online_check.blockSignals(True)
        self.settings_online_check.setChecked(self.online_search)
        self.settings_online_check.blockSignals(False)
        self._show_page(self.settings_page)

    def _taste_page(self):
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        box.setContentsMargins(26, 20, 26, 20)
        box.setSpacing(12)
        head = QHBoxLayout()
        title = QLabel("سلیقه‌ی من")
        title.setObjectName("tasteTitle")
        head.addWidget(title)
        head.addStretch(1)
        back = QPushButton("بازگشت")
        back.clicked.connect(self._back_from_taste)
        head.addWidget(back)
        box.addLayout(head)
        self.taste_summary = QLabel("")
        self.taste_summary.setObjectName("tasteSummary")
        self.taste_summary.setWordWrap(True)
        box.addWidget(self.taste_summary)
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFrameShape(QFrame.NoFrame)
        self.taste_body = QWidget()
        self.taste_layout = QVBoxLayout(self.taste_body)
        self.taste_layout.setContentsMargins(0, 0, 0, 0)
        self.taste_layout.setSpacing(14)
        scroll.setWidget(self.taste_body)
        box.addWidget(scroll, 1)
        return wrap

    def _back_from_taste(self):
        # برگشت از صفحه‌های سایدبار: هیرو و دکمه‌ها برمی‌گردند
        self.hero_card.setVisible(True)
        self.actions_row.setVisible(True)
        if getattr(self, "_summary_was_visible", None) is not None:
            self.summary_panel.setVisible(self._summary_was_visible)
            self._summary_was_visible = None
        if self.rows:
            self._show_page(self.table)
        else:
            self._show_page(self.empty_page)

    def _open_taste(self):
        self._show_page(self.taste_page)
        # آمار قبلی (قبل از اسکن/تعمیر) پاک می‌شود؛ هر بار تگ فعلی
        # فایل‌ها از نو خوانده می‌شود و نتیجه‌ی دیررس دور انداخته می‌شود.
        self._taste_generation = getattr(self, "_taste_generation", 0) + 1
        generation = self._taste_generation
        self._clear_taste_body()
        if not self.folders:
            self._render_taste(None)
            return
        # قوانین/سوییچ آنلاین رعایت می‌شود؛ نپذیرفتن یعنی فقط تگ فعلی.
        online = self.online_search and self._ensure_online_consent()
        self.taste_summary.setText("در حال شناسایی آهنگ‌ها…")
        self._taste_worker = TasteWorker(list(self.folders), online)
        self._taste_worker.progress.connect(
            lambda d, t, g=generation:
                self.taste_summary.setText(
                    f"در حال شناسایی آهنگ‌ها… {fa_num(d)} از {fa_num(t)}")
                if g == self._taste_generation else None)
        sig = tuple(self.folders)
        self._taste_worker.done.connect(
            lambda stats, songs, g=generation, sig=sig:
                self._on_taste_done(stats, songs, sig)
                if g == self._taste_generation else None)
        self._start(self._taste_worker)

    def _clear_taste_body(self):
        while self.taste_layout.count():
            item = self.taste_layout.takeAt(0)
            widget = item.widget()
            if widget:
                widget.hide()
                widget.setParent(None)
                widget.deleteLater()

    def _render_taste(self, stats):
        self._clear_taste_body()
        if not self.folders:
            self.taste_summary.setText("اول پوشه‌ی آهنگ‌ها را انتخاب کن")
            return
        if not stats or not stats["total"] or not stats["summary"]:
            self.taste_summary.setText("تگی پیدا نشد")
            return
        self.taste_summary.setText(
            f"{fa_num(stats['total'])} آهنگ · {stats['summary']}")
        sections = [("خواننده‌های محبوب", stats["artists"], False),
                    ("سبک‌ها", stats["genres"], True),
                    ("دهه‌ها", stats["decades"], True),
                    ("زبان‌ها", stats["languages"], True)]
        for head, entries, percent in sections:
            if not entries:
                continue
            total = sum(c for _k, c in entries) or 1
            card = QFrame()
            card.setObjectName("groupCard")
            inner = QVBoxLayout(card)
            inner.setContentsMargins(20, 14, 20, 14)
            inner.setSpacing(7)
            lab = QLabel(head)
            lab.setObjectName("tasteHead")
            inner.addWidget(lab)
            for name, count in entries:
                row = QHBoxLayout()
                row.setSpacing(10)
                name_lab = QLabel(name)
                name_lab.setObjectName("tasteRow")
                name_lab.setAlignment(
                    Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
                row.addWidget(name_lab, 1)
                bar = QProgressBar()
                bar.setRange(0, 100)
                bar.setValue(round(count * 100 / total))
                bar.setMinimumWidth(160)
                bar.setSizePolicy(QSizePolicy.Expanding,
                                  QSizePolicy.Fixed)
                bar.setTextVisible(False)
                row.addWidget(bar, 2)
                val = QLabel(f"{fa_num(round(count * 100 / total))}٪"
                             if percent else fa_num(count))
                val.setObjectName("tastePct")
                val.setFixedWidth(52)
                row.addWidget(val)
                inner.addLayout(row)
            self.taste_layout.addWidget(card)
        self.taste_layout.addStretch(1)


    def _invalidate_library_cache(self):
        self._library_songs = None
        self._library_sig = None
        self._mood_results.clear()

    def _on_taste_done(self, stats, songs, sig):
        # داده‌ی اصلاح‌شده‌ی سلیقه برای حال‌وهوا می‌ماند تا کتابخانه
        # دوباره خوانده/شناسایی نشود
        if sig == tuple(self.folders):
            self._library_songs = songs
            self._library_sig = sig
        self._render_taste(stats)

    # ---------------------------------------------------------- حال‌وهوا
    def _mood_page(self):
        wrap = QWidget()
        box = QVBoxLayout(wrap)
        box.setContentsMargins(26, 20, 26, 20)
        box.setSpacing(12)
        head = QHBoxLayout()
        title = QLabel("حال‌وهوا")
        title.setObjectName("tasteTitle")
        head.addWidget(title)
        head.addStretch(1)
        back = QPushButton("بازگشت")
        back.setCursor(Qt.PointingHandCursor)
        back.clicked.connect(self._back_from_taste)
        head.addWidget(back)
        box.addLayout(head)
        chips = FlowLayout(spacing=8)
        self.mood_chips = {}
        for mood in engine.MOOD_CHIPS:
            chip = QPushButton(engine.MOOD_LABELS[mood])
            chip.setObjectName("moodChip")
            chip.setCheckable(True)
            chip.setCursor(Qt.PointingHandCursor)
            chip.clicked.connect(
                lambda _c=False, m=mood: self._select_mood(m))
            self.mood_chips[mood] = chip
            chips.addWidget(chip)
        box.addLayout(chips)
        self.mood_summary = QLabel("")
        self.mood_summary.setObjectName("tasteSummary")
        self.mood_summary.setWordWrap(True)
        box.addWidget(self.mood_summary)
        self.mood_progress = ShimmerProgressBar()
        self.mood_progress.setFixedHeight(10)
        self.mood_progress.setRange(0, 0)  # نامعین تا نتیجه برسد
        self.mood_progress.setVisible(False)
        box.addWidget(self.mood_progress)
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFrameShape(QFrame.NoFrame)
        self.mood_body = QWidget()
        self.mood_layout = QVBoxLayout(self.mood_body)
        self.mood_layout.setContentsMargins(0, 0, 0, 0)
        self.mood_layout.setSpacing(14)
        scroll.setWidget(self.mood_body)
        box.addWidget(scroll, 1)
        return wrap

    def _open_mood(self):
        # لیست حال‌وهوا بلند است؛ هیرو/خلاصه/دکمه‌ها موقت کنار
        # می‌روند تا هر دو بخش در یک نگاه دیده شوند
        self._summary_was_visible = self.summary_panel.isVisible()
        self.hero_card.setVisible(False)
        self.summary_panel.setVisible(False)
        self.actions_row.setVisible(False)
        self._show_page(self.mood_page)
        self._select_mood(self._mood_selected)

    def _select_mood(self, mood):
        self._mood_selected = mood
        self._mood_song_offset = 0
        self._mood_artist_offset = 0
        for key, chip in self.mood_chips.items():
            chip.setChecked(key == mood)
        self._load_mood(mood)

    def _load_mood(self, mood, bypass_cache=False):
        self._mood_generation += 1
        generation = self._mood_generation
        if _worker_running(getattr(self, "_mood_worker", None)):
            self._mood_worker.cancel()
        self._clear_mood_body()
        if not self.folders:
            self.mood_progress.setVisible(False)
            self.mood_summary.setText("اول پوشه‌ی آهنگ‌ها را انتخاب کن")
            return
        # آنلاین فقط با سوییچ روشن و پذیرش قوانین؛ ردکردن در همین
        # جلسه دوباره پرسیده نمی‌شود و بخش محلی تنها می‌ماند
        online = False
        if self.online_search and not self._mood_consent_declined:
            online = self._ensure_online_consent()
            if not online:
                self._mood_consent_declined = True
        sig = tuple(self.folders)
        cached = None if bypass_cache else self._mood_results.get(
            (sig, mood, online, self._mood_song_offset,
             self._mood_artist_offset))
        if cached is not None:
            # بازکردن دوباره فوری است؛ نه اسکن، نه شبکه
            self.mood_progress.setVisible(False)
            self._render_mood(cached)
            return
        # داده‌ی اصلاح‌شده‌ی اسکن/سلیقه از حافظه؛ وگرنه ورکر با کش
        # جست‌وجوی موجود می‌خواند (کتابخانه از نو شناسایی نمی‌شود)
        songs = None
        if self._library_sig == sig and self._library_songs is not None:
            songs = self._library_songs
        elif self.rows and self._scan_sig == sig:
            songs = engine.songs_from_scan_rows(self.rows)
            self._library_songs, self._library_sig = songs, sig
        self.mood_summary.setText("در حال پیدا کردن آهنگ‌ها…")
        self.mood_progress.setVisible(True)
        self._mood_worker = MoodWorker(
            list(self.folders), mood, online, songs=songs,
            song_offset=self._mood_song_offset,
            artist_offset=self._mood_artist_offset,
            bypass_cache=bypass_cache)
        self._mood_worker.progress.connect(
            lambda d, t, g=generation:
                self.mood_summary.setText(
                    f"در حال شناسایی آهنگ‌ها… {fa_num(d)} از {fa_num(t)}")
                if g == self._mood_generation else None)
        self._mood_worker.local_ready.connect(
            lambda result, g=generation:
                self._on_mood_local(result, sig)
                if g == self._mood_generation else None)
        self._mood_worker.done.connect(
            lambda result, g=generation:
                self._on_mood_done(result, sig, online)
                if g == self._mood_generation else None)
        self._start(self._mood_worker)

    def _on_mood_local(self, result, sig):
        # بخش محلی فوری؛ کشف تازه هنوز در راه است
        if sig == tuple(self.folders) and result.get("songs") is not None:
            self._library_songs = result["songs"]
            self._library_sig = sig
        self._render_mood(result)

    def _on_mood_done(self, result, sig, online):
        self.mood_progress.setVisible(False)
        if sig == tuple(self.folders):
            if result.get("songs") is not None:
                self._library_songs = result["songs"]
                self._library_sig = sig
            stored = {k: v for k, v in result.items() if k != "songs"}
            self._mood_results[(sig, result["mood"], online,
                                self._mood_song_offset,
                                self._mood_artist_offset)] = stored
        self._render_mood(result)

    def _clear_mood_body(self):
        while self.mood_layout.count():
            item = self.mood_layout.takeAt(0)
            widget = item.widget()
            if widget:
                widget.hide()
                widget.setParent(None)
                widget.deleteLater()

    def _mood_song_row(self, title, artist, cover_data, on_click):
        row = MoodRowFrame()
        lay = QHBoxLayout(row)
        lay.setContentsMargins(14, 10, 14, 10)
        lay.setSpacing(14)
        tile = QLabel()
        tile.setFixedSize(56, 56)
        pix = rounded_cover(cover_data, 56) if cover_data else None
        tile.setPixmap(pix if pix is not None
                       else cover_tile(title or artist or "♪", 56))
        lay.addWidget(tile)
        texts = QVBoxLayout()
        texts.setSpacing(2)
        title_lab = QLabel(title)
        title_lab.setObjectName("moodSongTitle")
        title_lab.setAlignment(
            Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
        title_lab.setToolTip(title)
        texts.addWidget(title_lab)
        artist_lab = QLabel(artist)
        artist_lab.setObjectName("moodSongArtist")
        artist_lab.setAlignment(
            Qt.AlignRight | Qt.AlignAbsolute | Qt.AlignVCenter)
        artist_lab.setToolTip(artist)
        texts.addWidget(artist_lab)
        lay.addLayout(texts, 1)
        for widget in row.findChildren(QWidget):
            widget.setAttribute(Qt.WA_TransparentForMouseEvents)
        row.clicked.connect(on_click)
        return row


    def _choose_mood_link(self, deezer_url, spotify_query):
        """همیشه بپرس دیزر یا اسپاتیفای؛ انتخاب یاد گرفته نمی‌شود."""
        box = QMessageBox(self)
        box.setLayoutDirection(Qt.RightToLeft)
        box.setWindowTitle("باز کردن در")
        box.setText("کجا باز شود؟")
        deezer_btn = box.addButton("دیزر", QMessageBox.ActionRole)
        spotify_btn = box.addButton("اسپاتیفای", QMessageBox.ActionRole)
        box.addButton("انصراف", QMessageBox.RejectRole)
        if not (deezer_url or "").startswith("http"):
            deezer_btn.setEnabled(False)
        box.exec()
        clicked = box.clickedButton()
        if clicked is deezer_btn:
            QDesktopServices.openUrl(QUrl(deezer_url))
        elif clicked is spotify_btn:
            QDesktopServices.openUrl(
                QUrl(engine.spotify_search_url(spotify_query)))

    def _refresh_mood_list(self, which):
        if which == "songs":
            self._mood_song_offset += 5
        else:
            self._mood_artist_offset += 5
        self._load_mood(self._mood_selected, bypass_cache=True)

    def _mood_section(self, head, rows, empty_text, refresh=None):
        card = QFrame()
        card.setObjectName("groupCard")
        inner = QVBoxLayout(card)
        inner.setContentsMargins(20, 14, 20, 14)
        inner.setSpacing(8)
        head_row = QHBoxLayout()
        lab = QLabel(head)
        lab.setObjectName("tasteHead")
        head_row.addWidget(lab)
        head_row.addStretch(1)
        if refresh:
            btn = QPushButton("تازه‌سازی")
            btn.setObjectName("moodChip")
            btn.setCursor(Qt.PointingHandCursor)
            btn.clicked.connect(
                lambda _c=False, w=refresh: self._refresh_mood_list(w))
            head_row.addWidget(btn)
        inner.addLayout(head_row)
        if rows:
            for row in rows:
                inner.addWidget(row)
        elif empty_text:
            note = QLabel(empty_text)
            note.setObjectName("moodNote")
            note.setWordWrap(True)
            inner.addWidget(note)
        self.mood_layout.addWidget(card)
        return inner

    def _render_mood(self, result):
        self._clear_mood_body()
        mood = result.get("mood") or self._mood_selected
        label = engine.MOOD_LABELS.get(mood, mood)
        discoveries = result.get("discoveries") or []
        if result.get("loading_online"):
            self.mood_summary.setText(
                f"حال‌وهوای {label} — کشف‌های تازه در راه‌اند…")
            self.mood_progress.setVisible(True)
        else:
            self.mood_progress.setVisible(False)
            self.mood_summary.setText(
                f"حال‌وهوای {label} — فقط آهنگ و خواننده‌ی تازه.")
        song_rows = [
            self._mood_song_row(
                track.get("title") or "", track.get("artist") or "",
                track.get("cover_data"),
                lambda url=track.get("link") or "",
                       q=f"{track.get('artist') or ''} "
                         f"{track.get('title') or ''}":
                    self._choose_mood_link(url, q))
            for track in discoveries]
        empty = ("در حال پیدا کردن آهنگ‌ها…" if result.get("loading_online")
                 else result.get("error")
                 or "برای این حال‌وهوا آهنگی پیدا نشد.")
        self._mood_section("آهنگ‌ها", song_rows, empty, refresh="songs")
        artists, seen_artists = [], set()
        for item in list(result.get("related_artists") or []):
            if isinstance(item, str):
                item = {"name": item, "cover_data": None}
            name = item.get("name") or ""
            if name and name not in seen_artists:
                seen_artists.add(name)
                artists.append(item)
        artist_rows = [
            self._mood_song_row(
                item.get("name") or "", "", item.get("cover_data"),
                lambda url=item.get("link") or "",
                       q=item.get("name") or "":
                    self._choose_mood_link(
                        url if url.startswith(
                            "https://www.deezer.com/artist/") else "", q))
            for item in artists[:5]]
        self._mood_section(
            "خواننده‌ها", artist_rows,
            "خواننده‌ای پیدا نشد." if not result.get("loading_online")
            else "در حال پیدا کردن خواننده‌ها…", refresh="artists")
        if not result.get("online") and not result.get("loading_online"):
            note = QLabel("جستجوی آنلاین خاموش است؛ پیشنهاد تازه‌ای نیست.")
            note.setObjectName("moodNote")
            self.mood_layout.addWidget(note)
        self.mood_layout.addStretch(1)

    def _set_online_search(self, value):
        self.online_search = bool(value)
        QSettings("iGhermezi", "TagNava").setValue(
            "privacy/online_search", self.online_search)

    def _ensure_online_consent(self):
        """مودال ساده‌ی پذیرش قوانین قبل از اولین جستجوی آنلاین."""
        if not self.online_search or self._disclosure_accepted:
            return True
        rules = (
            "برای پیدا کردن تگ درست، اسم خواننده و اسم آهنگ به iTunes و "
            "MusicBrainz و Cover Art Archive و LRCLIB فرستاده می‌شود. "
            "برای پیشنهادهای «حال‌وهوا» هم اسم خواننده‌های برترت و "
            "اسم آهنگ‌ها ممکن است به Deezer فرستاده شود تا "
            "خواننده‌های مشابه و آهنگ‌هایشان پیدا شود. مثل هر "
            "درخواست اینترنتی، آدرس IP دستگاهت را هم "
            "می‌بینند.\n\n"
            "حساب کاربری و آمار و ردیاب نداریم و فایل آهنگت جایی "
            "فرستاده نمی‌شود.\n\n"
            "جستجوی آنلاین را هر وقت خواستی از تنظیمات خاموش کن؛ "
            "آن‌وقت هیچ درخواستی بیرون نمی‌رود.")
        while True:
            box = QMessageBox(self)
            box.setWindowTitle("قوانین")
            box.setText("برای ادامه، قوانین را بپذیر.")
            box.setMinimumWidth(380)
            view_btn = box.addButton("مشاهده قوانین",
                                     QMessageBox.ActionRole)
            yes_btn = box.addButton("قوانین را می‌پذیرم",
                                    QMessageBox.AcceptRole)
            box.addButton("انصراف", QMessageBox.RejectRole)
            box.exec()
            clicked = box.clickedButton()
            if clicked is view_btn:
                rules_box = QMessageBox(self)
                rules_box.setWindowTitle("قوانین")
                rules_box.setText(rules)
                rules_box.setMinimumWidth(420)
                rules_box.addButton("بستن", QMessageBox.AcceptRole)
                rules_box.exec()
                continue
            if clicked is not yes_btn:
                return False
            break
        self._disclosure_accepted = True
        QSettings("iGhermezi", "TagNava").setValue(
            "privacy/disclosure_accepted_v2", True)
        return True

    def _ask_resume(self):
        box = QMessageBox(self)
        box.setWindowTitle("TagNava")
        box.setText("ادامه از چک‌پوینت؟")
        box.setMinimumWidth(340)
        yes_btn = box.addButton("بله", QMessageBox.YesRole)
        box.addButton("نه", QMessageBox.NoRole)
        box.exec()
        return box.clickedButton() is yes_btn

    def _load_checkpoint(self):
        for folder in self.folders:
            checkpoint = engine.load_checkpoint(folder)
            if checkpoint:
                return checkpoint
        return None

    def _clear_checkpoints(self):
        for folder in self.folders:
            engine.clear_checkpoint(folder)

    def _checkpoint_valid(self, checkpoint):
        """چک‌پوینت فقط وقتی ادامه می‌یابد که همه‌ی ردیف‌هایش داخل
        پوشه‌های انتخاب‌شده باشند."""
        rows = (checkpoint.get("scan_rows") or []) + \
            (checkpoint.get("apply_queue") or [])
        return all(engine.is_in_selected_folders(r.get("path", ""),
                                                 self.folders)
                   for r in rows if r.get("path"))

    def start_scan(self, resume="ask"):
        typed = self.folder_edit.text().strip()
        if typed and typed not in self.folders \
                and Path(typed).is_dir():
            self._add_folder(typed)
            self.folder_edit.clear()
        self.folders = [f for f in self.folders if Path(f).is_dir()]
        self._refresh_folders_ui()
        if not self.folders:
            self._message("پوشه پیدا نشد؛ اول پوشه‌ی موزیک را انتخاب کن.")
            return
        if not self._ensure_online_consent():
            return
        checkpoint = self._load_checkpoint()
        if checkpoint and not self._checkpoint_valid(checkpoint):
            self._clear_checkpoints()
            checkpoint = None
            if resume not in ("ask", None):
                resume = None
            self._message("کار قبلی با پوشه‌های انتخاب‌شده نمی‌خواند؛ "
                          "از اول اسکن کن.")
        if checkpoint and resume == "ask":
            if self._ask_resume():
                resume = checkpoint
            else:
                self._clear_checkpoints()
                resume = None
        elif resume == "ask":
            resume = None
        if isinstance(resume, dict) and resume.get("phase") == "apply":
            self._resume_apply(resume)
            return
        resume_rows = resume.get("scan_rows") \
            if isinstance(resume, dict) else None
        self.apply_completed = False
        self.applied_indices = set()
        self.hero_card.setVisible(True)
        self.actions_row.setVisible(True)
        for widget in (self.restore_btn, self.done_restore_btn,
                       self.nav_restore_item):
            if widget is not None:
                widget.setVisible(False)
        self._scan_sig = tuple(self.folders)
        self._set_busy(True)
        self.progress.setVisible(True)
        self._show_page(self.empty_page)
        self.center_spinner.setVisible(True)
        self.empty_title.setText("در حال جستجوی آهنگ‌ها…")
        self.progress.setRange(0, 0)
        self.worker = ScanWorker(
            self.folders, resume_rows=resume_rows,
            duplicates=self.dup_toggle.isChecked(),
            online=self.online_search)
        self.rows = list(resume_rows or [])
        self.worker.progress.connect(self._on_progress)
        self.worker.row_found.connect(self._on_row_found)
        self.worker.done.connect(self._on_scan_done)
        self.worker.failed.connect(self._on_scan_failed)
        self._start(self.worker)

    def _on_row_found(self, row):
        # آهنگ‌ها حین اسکن یکی‌یکی توی جدول ظاهر می‌شوند
        self.rows.append(row)
        self.center_spinner.setVisible(False)
        self.render_rows(self.rows)
        self._refresh_categories()

    def _on_progress(self, done, total, phase):
        self.phase.setText(f"{phase} {done} از {total}" if total else phase)
        if total:
            self.progress.setRange(0, total)
            self.progress.setValue(done)

    def _on_scan_done(self, rows):
        self.rows = rows
        # داده‌ی اصلاح‌شده‌ی همین اسکن خوراک حال‌وهوا می‌شود؛
        # کتابخانه برای آن صفحه دوباره اسکن نمی‌شود.
        self._library_songs = engine.songs_from_scan_rows(rows)
        self._library_sig = self._scan_sig or tuple(self.folders)
        self._mood_results.clear()
        if self.dup_toggle.isChecked():
            engine.detect_duplicates(self.rows)
        else:
            engine.clear_duplicate_marks(self.rows)
        self._set_busy(False)
        self.progress.setVisible(False)
        self.center_spinner.setVisible(False)
        self.phase.setText(f"تمام شد — {len(rows)} فایل بررسی شد.")
        self.render_rows(rows)
        self.summary_panel.setVisible(True)
        fade_in(self.summary_panel)
        self.update_summary()
        for btn in (self.rename_btn, self.restore_btn):
            btn.setEnabled(True)
        self._refresh_restore_visibility()

    def _network_dialog(self):
        box = QMessageBox(self)
        box.setWindowTitle("TagNava")
        box.setText("اتصال اینترنت قطع شد")
        box.setMinimumWidth(380)
        continue_btn = box.addButton("ادامه از همان‌جا",
                                     QMessageBox.AcceptRole)
        box.addButton("لغو", QMessageBox.RejectRole)
        return box, continue_btn

    def _ask_network_resume(self):
        """همان لحظه‌ی قطع نت، نه دفعه‌ی بعد."""
        box, continue_btn = self._network_dialog()
        box.exec()
        return box.clickedButton() is continue_btn

    def _on_scan_failed(self, error, is_network):
        self._set_busy(False)
        self.progress.setVisible(False)
        self.center_spinner.setVisible(False)
        self.phase.setText("")
        checkpoint = self._load_checkpoint()
        if is_network:
            if self._ask_network_resume():
                # از نقطه‌ی قطع‌شدن؛ اگر نت هنوز قطع باشد،
                # همین دیالوگ دوباره می‌آید
                self.start_scan(resume=checkpoint)
            else:
                # لغو: چک‌پوینت برای بعد می‌ماند
                self._reset_to_initial()
                self.phase.setText("اتصال اینترنت قطع شد")
        elif checkpoint:
            self._message(f"خطا: {error}")
            if self._ask_resume():
                self.start_scan(resume=checkpoint)
        else:
            self._message(f"خطا: {error}")

    def _on_apply_network_failed(self, _result):
        self._dot_timer.stop()
        self._set_busy(False)
        self._prune_applied_rows()
        checkpoint = self._load_checkpoint()
        if checkpoint and self._ask_network_resume():
            self._resume_apply(checkpoint)
        else:
            # لغو: چک‌پوینت برای بعد می‌ماند؛ اسکن دوباره ادامه‌اش می‌دهد
            self._reset_to_initial()
            self.phase.setText("اتصال اینترنت قطع شد")

    def _on_failed(self, error):
        self._set_busy(False)
        self.progress.setVisible(False)
        self.center_spinner.setVisible(False)
        self.phase.setText("")
        self._message(f"خطا: {error}")

    def _set_busy(self, busy):
        self.scan_btn.setEnabled(not busy)
        if getattr(self, "dup_toggle", None) is not None:
            self.dup_toggle.setEnabled(not busy)
        if busy:
            for btn in (self.apply_btn, self.rename_btn, self.restore_btn):
                btn.setEnabled(False)
        # وینیل و اکولایزر با وضعیت کار هماهنگ می‌شوند
        AnimationClock.instance().set_mode("active" if busy else "idle")
        for eq in (getattr(self, "hero_eq", None),
                   getattr(self, "current_eq", None)):
            if eq is not None:
                eq.set_active(busy)

    def render_rows(self, rows):
        self.row_checks = [None] * len(rows)

        self._show_page(self.table)
        self.table.setRowCount(len(rows))
        self.render_gen += 1
        self.tile_labels = {}
        cover_tasks = []
        for i, r in enumerate(rows):
            self.table.setRowHeight(i, 66)
            if r.get("proposal") and r["status"] != "done" and not (r.get("duplicate") or {}).get(
                    "delete"):
                chk = QCheckBox()
                chk.setChecked(r["status"] == "certain")
                self.row_checks[i] = chk
                chk.stateChanged.connect(
                    lambda _s: self.update_summary())
                holder = QWidget()
                h = QHBoxLayout(holder)
                h.setContentsMargins(0, 0, 0, 0)
                h.setAlignment(Qt.AlignCenter)
                h.addWidget(chk)
                self.table.setCellWidget(i, 0, holder)
            self.table.setCellWidget(i, 1, self._file_cell(r, i))
            proposal = r.get("proposal") or {}
            cover_tasks.append((i, proposal.get("artwork_url", ""),
                                r.get("path", ""), r.get("format", "")))
            self.table.setCellWidget(i, 2, self._pill(r["status"], r))
            old = r.get("old", {})
            self.table.setItem(i, 3, self._ltr_item(
                f"{old.get('artist', '')} — {old.get('title', '')}"
                .strip(" —") or "—"))
            candidates = r.get("candidates") or []
            if len(candidates) > 1:
                combo = QComboBox()
                combo.setLayoutDirection(Qt.LeftToRight)
                combo.setEditable(True)
                combo.lineEdit().setReadOnly(True)
                combo.lineEdit().setAlignment(Qt.AlignLeft)
                for c in candidates:
                    combo.addItem(
                        "\u200e" + f"{c['artist']} — {c['title']}")
                combo.lineEdit().setCursorPosition(0)
                combo.currentIndexChanged.connect(
                    lambda _i, c=combo: c.lineEdit().setCursorPosition(0))
                combo.currentIndexChanged.connect(
                    lambda idx, row=i, cands=candidates:
                    self._candidate_cover(row, cands, idx))
                holder = QWidget()
                holder.setLayoutDirection(Qt.LeftToRight)
                h = QHBoxLayout(holder)
                h.setContentsMargins(6, 8, 6, 8)
                h.addWidget(combo)
                self.table.setCellWidget(i, 4, holder)
            elif r.get("proposal"):
                p = r["proposal"]
                text = f"{p['artist']} — {p['title']}"
                if p.get("album"):
                    text += f"\n{p['album']}"
                self.table.setItem(i, 4, self._ltr_item(text, bold=True))
            else:
                self.table.setItem(i, 4, self._ltr_item("—"))
        self._refresh_categories()
        self.cover_worker = CoverWorker(
            self.render_gen, cover_tasks, self.cover_cache)
        self.cover_worker.cover.connect(self._on_cover)
        self._start(self.cover_worker)

    def _on_cover(self, generation, row, data):
        if generation != self.render_gen:
            return
        label = self.tile_labels.get(row)
        pix = rounded_cover(data, 46) if label else None
        if pix:
            label.setPixmap(pix)
            fade_in(label, duration=320)

    def _candidate_cover(self, row, candidates, idx):
        # با عوض‌کردن گزینه‌ی نامطمئن، کاور کاشی هم همان گزینه شود
        if not (0 <= idx < len(candidates)):
            return
        url = candidates[idx].get("artwork_url", "")
        r = self.rows[row] if row < len(self.rows) else {}
        worker = CoverWorker(self.render_gen,
                             [(row, url, r.get("path", ""),
                               r.get("format", ""))],
                             self.cover_cache)
        worker.cover.connect(self._on_cover)
        self._start(worker)

    def _file_cell(self, r, row=0):
        holder = QWidget()
        h = QHBoxLayout(holder)
        h.setContentsMargins(10, 8, 10, 8)
        h.setSpacing(14)
        holder.setLayoutDirection(Qt.LeftToRight)
        tile = QLabel()
        tile.setFixedSize(46, 46)
        tile.setPixmap(cover_tile(r["file"], 46))
        self.tile_labels[row] = tile
        h.addWidget(tile)
        texts = QVBoxLayout()
        texts.setSpacing(1)
        texts.setAlignment(Qt.AlignVCenter)
        name = ElidedLabel(r["file"])
        name.setStyleSheet("font-weight: 800; font-size: 14px;")
        texts.addWidget(name)
        dup = r.get("duplicate")
        if dup:
            if dup.get("delete"):
                info = QLabel("تکراری — حذف می‌شود")
                info.setStyleSheet(
                    f"color: {STATUS_COLORS['duplicate']};"
                    " font-size: 11px; font-weight: 700;")
                info.setToolTip(f"نگه‌داشته: {dup.get('keep', '')}")
            else:
                info = QLabel("تکراری — نگه داشته می‌شود")
                info.setStyleSheet(
                    "color: #3ecf8e; font-size: 11px; font-weight: 700;")
            texts.addWidget(info)
        if r.get("misnamed"):
            warn = QLabel("پسوند فایل اشتباه است")
            warn.setStyleSheet("color: #f5b84c; font-size: 11.5px;")
            texts.addWidget(warn)
        h.addLayout(texts, 1)
        return holder

    @staticmethod
    def _pill(status, row=None):
        holder = QWidget()
        if row and row.get("duplicate"):
            v = QVBoxLayout(holder)
            v.setContentsMargins(4, 3, 4, 3)
            v.setSpacing(3)
            v.setAlignment(Qt.AlignCenter)
            v.addWidget(StatusPill(status, compact=True),
                        alignment=Qt.AlignCenter)
            v.addWidget(StatusPill("duplicate", compact=True),
                        alignment=Qt.AlignCenter)
            return holder
        h = QHBoxLayout(holder)
        h.setContentsMargins(4, 0, 4, 0)
        h.setAlignment(Qt.AlignCenter)
        h.addWidget(StatusPill(status))
        return holder

    @staticmethod
    def _ltr_item(text, bold=False):
        # نشانه‌ی LRM تا متن لاتین داخل جدول راست‌چین برعکس چیده نشود
        item = QTableWidgetItem("\u200e" + text.replace("\n", "\n\u200e"))
        item.setFlags(Qt.ItemIsEnabled)
        item.setToolTip(text)
        item.setTextAlignment(Qt.AlignLeft | Qt.AlignVCenter)
        if bold:
            item.setFont(QFont(FONT_FAMILY, 10, QFont.Bold))
            item.setForeground(QColor(text_color()))
        return item

    def _selected_rows(self):
        selected = []
        for i, r in enumerate(self.rows):
            holder = self.table.cellWidget(i, 0)
            if not holder:
                continue
            chk = holder.findChild(QCheckBox)
            if not chk or not chk.isChecked():
                continue
            row = dict(r)
            row["_idx"] = i
            holder4 = self.table.cellWidget(i, 4)
            combo = holder4.findChild(QComboBox) if holder4 else None
            if combo is not None:
                idx = combo.currentIndex()
                if 0 <= idx < len(row.get("candidates", [])):
                    row["proposal"] = row["candidates"][idx]
            if row.get("proposal"):
                selected.append(row)
        return selected

    def _run_action(self, fn):
        self._set_busy(True)
        self.phase.setText("در حال انجام…")
        self.worker = ActionWorker(fn)
        self.worker.done.connect(self._on_action_done)
        self.worker.failed.connect(self._on_failed)
        self._start(self.worker)

    def _on_action_done(self, text):
        self._set_busy(False)
        self.phase.setText("")
        for btn in (self.rename_btn, self.restore_btn):
            btn.setEnabled(True)
        self.update_summary()
        self._message(text)

    # ------------------------------------------------------ apply flow
    def apply_selected(self):
        """شروع تغییرات: صفحه‌ی پیشرفت زنده با صف آهنگ‌های انتخاب‌شده."""
        selected = self._selected_rows()
        # حذف تکراری‌ها آخر صف: اول تگ نسخه‌ی نگه‌داشته اعمال شود
        queue = selected + self._duplicate_delete_rows()
        if any(not engine.is_in_selected_folders(r.get("path", ""),
                                                 self.folders)
               for r in queue):
            self._message("بعضی آهنگ‌ها مال پوشه‌های انتخاب‌شده "
                          "نیستند؛ از اول اسکن کن.")
            return
        if not queue:
            self._message("چیزی انتخاب نشده.")
            return
        if not self._ensure_online_consent():
            return
        self.apply_queue = queue
        self.apply_done_count = 0
        self.applied_indices = set()
        self.actions_row.setVisible(False)
        self._build_queue(queue)
        self._update_apply_header()
        self.summary_panel.setVisible(False)
        self.hero_card.setVisible(False)  # فضای بیشتر برای صف زنده
        self._show_page(self.applying_page)
        for widget in (self.restore_btn, self.nav_restore_item):
            if widget is not None:
                widget.setVisible(False)
        self._set_busy(True)
        self.cancel_btn.setEnabled(True)
        self.cancel_btn.setText("لغو ادامه‌ی تغییرات")
        self._dot_timer.start()
        self.apply_worker = ApplyWorker(self.folders, queue,
                                        scan_rows=self.rows,
                                        online=self.online_search)
        self.apply_worker.item_started.connect(self._on_item_started)
        self.apply_worker.stage_changed.connect(self._on_stage_changed)
        self.apply_worker.item_done.connect(self._on_item_done)
        self.apply_worker.all_done.connect(self._on_apply_done)
        self.apply_worker.network_failed.connect(
            self._on_apply_network_failed)
        self._start(self.apply_worker)

    def _build_queue(self, rows):
        self.queue_list.clear()
        self.queue_widgets = []
        for row in rows:
            holder = QWidget()
            holder.setObjectName("queueRow")
            h = QHBoxLayout(holder)
            h.setContentsMargins(14, 8, 14, 8)
            h.setSpacing(14)
            state = QLabel("○")
            state.setFixedWidth(26)
            state.setAlignment(Qt.AlignCenter)
            state.setStyleSheet(f"color: {muted_color()}; font-size: 16px;")
            h.addWidget(state)
            tile = QLabel()
            tile.setFixedSize(44, 44)
            src = self.tile_labels.get(row.get("_idx"))
            pix = src.pixmap() if src else None
            tile.setPixmap(pix if pix and not pix.isNull()
                           else cover_tile(row["file"], 44))
            h.addWidget(tile)
            p = row.get("proposal") or {}
            label = f"{p.get('artist', '')} — {p.get('title', '')}" \
                .strip(" —") or row["file"]
            name = QLabel("\u200e" + label)
            name.setStyleSheet("font-weight: 800; font-size: 14px;")
            h.addWidget(name, 1)
            holder.setLayoutDirection(Qt.LeftToRight)
            # جهت کلی ردیف راست‌چین بماند؛ فقط اسم لاتین چپ‌چین است
            holder.setLayoutDirection(Qt.RightToLeft)
            info = QLabel("در صف")
            info.setObjectName("sumLab")
            h.addWidget(info)
            holder.setStyleSheet(
                "QWidget#queueRow { background: %s;"
                " border: 1px solid %s; border-radius: 16px; }"
                % (("rgba(122,31,43,0.04)", "rgba(122,31,43,0.12)")
                   if LIGHT else
                   ("rgba(255,255,255,0.03)", "rgba(255,255,255,0.06)")))
            item = QListWidgetItem(self.queue_list)
            item.setSizeHint(holder.sizeHint())
            self.queue_list.addItem(item)
            self.queue_list.setItemWidget(item, holder)
            self.queue_widgets.append(
                {"holder": holder, "state": state, "info": info,
                 "name": name, "item": item})

    def _set_queue_state(self, i, kind, info_text):
        w = self.queue_widgets[i]
        styles = {
            "pending": ("○", muted_color(),
                        "rgba(122,31,43,0.04)" if LIGHT else "rgba(255,255,255,0.03)",
                        "rgba(122,31,43,0.12)" if LIGHT else "rgba(255,255,255,0.06)"),
            "current": ("◐", GOLD, "rgba(122,31,43,0.32)",
                        "rgba(232,179,75,0.55)"),
            "done": ("✓", "#3ecf8e", "rgba(62,207,142,0.07)",
                     "rgba(62,207,142,0.28)"),
            "failed": ("✕", "#fb7a93", "rgba(251,122,147,0.08)",
                       "rgba(251,122,147,0.35)"),
            "skipped": ("—", muted_color(),
                        "rgba(122,31,43,0.03)" if LIGHT else "rgba(255,255,255,0.02)",
                        "rgba(122,31,43,0.10)" if LIGHT else "rgba(255,255,255,0.05)"),
        }
        icon, color, bg, border = styles[kind]
        w["state"].setText(icon)
        w["state"].setStyleSheet(
            f"color: {color}; font-size: 16px; font-weight: 800;")
        w["info"].setText(info_text)
        w["info"].setStyleSheet(
            f"color: {color}; font-size: 12px; font-weight: 700;")
        w["holder"].setStyleSheet(
            f"QWidget#queueRow {{ background: {bg};"
            f" border: 1px solid {border}; border-radius: 16px; }}")
        w["name"].setStyleSheet(
            "font-weight: 800; font-size: 14px;"
            + (f" color: {muted_color()};" if kind in ("pending", "skipped")
               else f" color: {text_color()};"))

    def _update_apply_header(self):
        total = len(self.apply_queue)
        done = self.apply_done_count
        percent = int(done * 100 / total) if total else 0
        self.percent_label.setText(f"{fa_num(percent)}٪")
        self.apply_bar.setValue(percent)
        self.apply_counts.setText(
            f"{fa_num(done)} از {fa_num(total)} آهنگ انجام شد — "
            f"{fa_num(total - done)} آهنگ مانده")

    def _on_item_started(self, i):
        row = self.apply_queue[i]
        self._set_queue_state(i, "current", "در حال انجام…")
        self.queue_list.scrollToItem(self.queue_widgets[i]["item"])
        p = row.get("proposal") or {}
        label = f"{p.get('artist', '')} — {p.get('title', '')}" \
            .strip(" —") or row["file"]
        self.current_name.setText("\u200e" + label)
        self.current_file.setText("\u200e" + row["file"])
        src = self.tile_labels.get(row.get("_idx"))
        pix = src.pixmap() if src else None
        if pix and not pix.isNull():
            self.current_tile.setPixmap(pix.scaled(
                72, 72, Qt.KeepAspectRatio, Qt.SmoothTransformation))
        else:
            self.current_tile.setPixmap(cover_tile(row["file"], 72))
        while self.current_pill_holder.count():
            item = self.current_pill_holder.takeAt(0)
            widget = item.widget()
            if widget:
                widget.hide()
                widget.setParent(None)
                widget.deleteLater()
        self.current_pill_holder.addWidget(StatusPill(
            "duplicate" if row.get("_delete_duplicate")
            else row["status"]))
        self._stage_text = "شروع"
        self._refresh_stage_label()

    def _on_stage_changed(self, _i, text):
        self._stage_text = text
        self._refresh_stage_label()

    def _refresh_stage_label(self):
        dots = "…"[:0] + "." * (self._dot_tick % 4)
        self.current_stage.setText(f"الان: {self._stage_text}{dots}")

    def _tick_dots(self):
        self._dot_tick += 1
        if self.stack.currentWidget() is self.applying_page:
            self._refresh_stage_label()

    def _on_item_done(self, i, ok, info):
        self.apply_done_count += 1
        self._set_queue_state(i, "done" if ok else "failed", info)
        self._update_apply_header()
        if ok:
            idx = self.apply_queue[i].get("_idx")
            if idx is not None:
                self.applied_indices.add(idx)

    def _cancel_apply(self):
        if _worker_running(self.apply_worker):
            self.apply_worker.cancel()
            self.cancel_btn.setEnabled(False)
            self.cancel_btn.setText("بعد از این آهنگ متوقف می‌شود…")

    def _prune_applied_rows(self):
        """آهنگ‌های موفق از لیست نتایج حذف می‌شوند؛ بقیه با انتخابشان می‌مانند."""
        if not self.applied_indices:
            return
        keep = []
        for i, row in enumerate(self.rows):
            if i in self.applied_indices:
                continue
            chk = self.row_checks[i] if i < len(self.row_checks) else None
            holder4 = self.table.cellWidget(i, 4)
            combo = holder4.findChild(QComboBox) if holder4 else None
            keep.append((row, bool(chk and chk.isChecked()),
                         combo.currentIndex() if combo else -1))
        self.rows = [row for row, _c, _x in keep]
        self.render_rows(self.rows)
        for i, (_row, checked, combo_idx) in enumerate(keep):
            chk = self.row_checks[i] if i < len(self.row_checks) else None
            if chk is not None:
                chk.blockSignals(True)
                chk.setChecked(checked)
                chk.blockSignals(False)
            holder4 = self.table.cellWidget(i, 4)
            combo = holder4.findChild(QComboBox) if holder4 else None
            if combo is not None and 0 <= combo_idx < combo.count():
                combo.blockSignals(True)
                combo.setCurrentIndex(combo_idx)
                combo.blockSignals(False)
        self.applied_indices = set()
        self.update_summary()

    def _on_apply_done(self, result):
        self._invalidate_library_cache()
        self._scan_sig = None
        self._dot_timer.stop()
        self._set_busy(False)
        # وینیل روی صفحه‌ی پایان آرام‌آرام می‌ایستد
        AnimationClock.instance().set_mode("finished")
        self._prune_applied_rows()
        if result["applied"] > 0 or result.get("deleted", 0) > 0:
            self.apply_completed = True
        self._refresh_restore_visibility()
        for btn in (self.rename_btn, self.restore_btn):
            btn.setEnabled(True)
        # ردیف‌های نرسیده (لغو) در صف مشخص شوند
        for i in range(len(self.apply_queue)):
            if self.queue_widgets[i]["info"].text() == "در صف":
                self._set_queue_state(i, "skipped", "انجام نشد")
        total = max(len(self.apply_queue), 1)
        self.percent_label.setText(
            f"{fa_num(int(self.apply_done_count * 100 / total))}٪")
        if result["cancelled"]:
            self.done_title.setText("تغییرات متوقف شد")
            self.done_check.setText("■")
            check_color = "#f0b35e"
        elif result["failed"]:
            self.done_title.setText("تغییرات با چند خطا تمام شد")
            self.done_check.setText("!")
            check_color = "#f0b35e"
        else:
            self.done_title.setText("تغییرات انجام شد")
            self.done_check.setText("✓")
            check_color = "#3ecf8e"
        self.done_check.setStyleSheet(
            f"font-size: 44px; font-weight: 800; color: {check_color};"
            f" border: 2px solid {check_color}; border-radius: 42px;"
            f" background: rgba(255,255,255,0.05);")
        parts = [f"{fa_num(result['applied'])} آهنگ درست شد"]
        if result.get("deleted"):
            parts.append(f"{fa_num(result['deleted'])} تکراری حذف شد")
        if result["with_cover"]:
            parts.append(f"{fa_num(result['with_cover'])} کاور")
        if result["with_lyrics"]:
            parts.append(f"{fa_num(result['with_lyrics'])} متن آهنگ")
        if result["failed"]:
            parts.append(f"{fa_num(result['failed'])} ناموفق")
        if result["skipped"]:
            parts.append(f"{fa_num(result['skipped'])} انجام‌نشده")
        self.done_sub.setText(" · ".join(parts))
        self.done_errors.setText(
            "\n".join(result["errors"][:6]) if result["errors"] else "")
        # هر سه گزینه همیشه روی صفحه‌ی پایان‌اند؛ چه موفق، چه ناموفق،
        # چه لغوشده و چه صفر آهنگ اعمال شده باشد
        for btn in (self.done_results_btn, self.done_restore_btn,
                    self.done_finish_btn):
            btn.setVisible(True)
            btn.setEnabled(True)
        self.done_restore_btn.setEnabled(self._backup_exists())
        self.hero_card.setVisible(False)
        self.summary_panel.setVisible(False)
        self.actions_row.setVisible(False)
        self._show_page(self.done_page)

    def _open_results_folder(self):
        """«نمایش نتایج»: پوشه‌ی آهنگ‌ها در فایل‌اکسپلورر باز می‌شود و
        برنامه روی صفحه‌ی پایان می‌ماند تا کاربر پایان کار یا
        بازگردانی را بزند."""
        if not self.folder:
            return
        try:
            if hasattr(os, "startfile"):  # ویندوز
                os.startfile(self.folder)
            elif sys.platform == "darwin":
                subprocess.Popen(["open", self.folder])
            else:
                subprocess.Popen(["xdg-open", self.folder])
        except Exception as exc:  # noqa: BLE001
            self._message(f"خطا: {exc}")

    def _resume_apply(self, checkpoint):
        """ادامه‌ی اعمال از چک‌پوینت: انجام‌شده‌ها رد می‌شوند."""
        self.rows = checkpoint.get("scan_rows") or []
        queue = checkpoint.get("apply_queue") or []
        applied = checkpoint.get("applied_files") or []
        applied_set = set(applied)
        remaining = [r for r in queue
                     if r.get("path") not in applied_set
                     and r["file"] not in applied_set]
        if any(r.get("_delete_duplicate") for r in queue):
            self.dup_toggle.blockSignals(True)
            self.dup_toggle.setChecked(True)
            self.dup_toggle.blockSignals(False)
        # ردیف‌های قبلاً موفق از لیست داخلی حذف می‌شوند (باگ قبلی)
        self.applied_indices = {
            i for i, r in enumerate(self.rows)
            if r.get("path") in applied_set
            or r["file"] in applied_set}
        self.render_rows(self.rows)
        self._prune_applied_rows()
        if not remaining:
            # همه انجام شده بود؛ مستقیم صفحه‌ی پایان
            self.apply_queue = queue
            self.apply_done_count = len(queue)
            self._build_queue(queue)
            deleted = sum(1 for r in queue
                          if r.get("_delete_duplicate"))
            self._on_apply_done({
                "applied": len(applied) - deleted, "deleted": deleted,
                "failed": 0, "skipped": 0,
                "with_cover": 0, "with_lyrics": 0, "errors": [],
                "cancelled": False})
            return
        self.apply_queue = remaining
        self.apply_done_count = 0
        self.actions_row.setVisible(False)
        self._build_queue(remaining)
        self._update_apply_header()
        self.summary_panel.setVisible(False)
        self.hero_card.setVisible(False)
        self._show_page(self.applying_page)
        self._set_busy(True)
        self.cancel_btn.setEnabled(True)
        self.cancel_btn.setText("لغو ادامه‌ی تغییرات")
        self._dot_timer.start()
        self.apply_worker = ApplyWorker(
            self.folders, remaining, scan_rows=self.rows,
            applied_files=applied, queue_rows=queue,
            online=self.online_search)
        self.apply_worker.item_started.connect(self._on_item_started)
        self.apply_worker.stage_changed.connect(self._on_stage_changed)
        self.apply_worker.item_done.connect(self._on_item_done)
        self.apply_worker.all_done.connect(self._on_apply_done)
        self.apply_worker.network_failed.connect(
            self._on_apply_network_failed)
        self._start(self.apply_worker)

    def _back_to_results(self):
        self._show_page(self.table)
        self.hero_card.setVisible(True)
        self.summary_panel.setVisible(True)
        self.actions_row.setVisible(True)
        self.rename_btn.setEnabled(bool(self.rows))
        self.restore_btn.setEnabled(True)
        self._refresh_restore_visibility()
        self.update_summary()

    def _reset_to_initial(self):
        """حالت اول برنامه: بدون نتایج، آمار صفر، بازگردانی مخفی."""
        AnimationClock.instance().set_mode("idle")
        self.rows = []
        self.row_checks = []
        self.apply_queue = []
        self.queue_widgets = []
        self.queue_list.clear()
        self.applied_indices = set()
        self.apply_completed = False
        self.render_gen += 1
        self.table.setRowCount(0)
        self.summary_panel.setVisible(False)
        self.hero_card.setVisible(True)
        self.actions_row.setVisible(True)
        self.progress.setVisible(False)
        self.center_spinner.setVisible(False)
        self.phase.setText("")
        for btn in (self.apply_btn, self.rename_btn, self.restore_btn):
            btn.setEnabled(False)
        for widget in (self.restore_btn, self.nav_restore_item):
            if widget is not None:
                widget.setVisible(False)
        self.dup_count_label.setText("—")
        self._refresh_categories()
        self._show_page(self.empty_page)

    def _finish_work(self):
        """پایان کار: پرسش حذف بکاپ، بعد برگشت به حالت اول."""
        box = QMessageBox(self)
        box.setWindowTitle("پایان کار")
        box.setText("بکاپ پاک شود؟")
        box.setMinimumWidth(340)
        yes_btn = box.addButton("بله", QMessageBox.YesRole)
        box.addButton("نه", QMessageBox.NoRole)
        box.exec()
        if box.clickedButton() is yes_btn:
            for folder in self.folders:
                backup_dir = Path(folder) / engine.BACKUP_DIRNAME
                # فقط بکاپ خودمان: پوشه‌ای که فایل بکاپ تگ دارد
                if (backup_dir / "tags_backup.json").is_file() or \
                        (backup_dir / "duplicates.json").is_file():
                    shutil.rmtree(backup_dir, ignore_errors=True)
        self._clear_checkpoints()
        self._reset_to_initial()

    def rename_selected(self):
        selected = self._selected_rows()
        if not selected:
            self._message("چیزی انتخاب نشده.")
            return
        if any(not engine.is_in_selected_folders(r.get("path", ""),
                                                 self.folders)
               for r in selected):
            self._message("بعضی آهنگ‌ها مال پوشه‌های انتخاب‌شده "
                          "نیستند؛ از اول اسکن کن.")
            return
        folders = list(self.folders)

        def work():
            renamed, errors = 0, []
            for folder in folders:
                rows = [r for r in selected
                        if engine.is_in_selected_folders(
                            r.get("path", ""), [folder])]
                if not rows:
                    continue
                d = engine.rename_rows(folder, rows)
                renamed += d["renamed"]
                errors.extend(d["errors"])
            text = f"تغییر نام شد: {renamed} فایل"
            if errors:
                text += "\nخطاها:\n" + "\n".join(errors)
            return text

        self._run_action(work)

    def restore(self, from_finish=False):
        if not self.folders:
            self._message("اول پوشه را اسکن کن.")
            return
        if not from_finish:
            answer = QMessageBox.question(
                self, "بازگردانی", "تگ‌ها به حالت قبل از اصلاح برگردند؟")
            if answer != QMessageBox.Yes:
                return
        folders = list(self.folders)

        def work():
            restored, errors = 0, []
            for folder in folders:
                if not engine.has_backup(folder):
                    continue
                d = engine.restore_backup(folder)
                restored += d["restored"]
                errors.extend(d["errors"])
            text = f"بازگردانی شد: {restored} فایل"
            if errors:
                text += "\nخطاها:\n" + "\n".join(errors)
            return text

        if from_finish:
            self._set_busy(True)
            self.phase.setText("در حال انجام…")
            self.worker = ActionWorker(work)
            self.worker.done.connect(self._on_restore_done)
            self.worker.failed.connect(self._on_failed)
            self._start(self.worker)
        else:
            self._run_action(work)

    def _on_restore_done(self, _text):
        self._set_busy(False)
        self._clear_checkpoints()
        self._reset_to_initial()

    def _message(self, text):
        QMessageBox.information(self, "TagNava", text)


def main():
    set_windows_app_id()
    app = QApplication(sys.argv)
    icon = app_icon()
    if icon is not None:
        app.setWindowIcon(icon)
    app.setLayoutDirection(Qt.RightToLeft)
    family = load_fonts() or "Segoe UI"
    app.setFont(QFont(family, 10))
    app.setStyleSheet(STYLE)
    window = MainWindow()
    window.show()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
