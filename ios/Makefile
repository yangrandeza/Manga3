ARCHS = armv7
TARGET = iphone:clang:9.3:9.0

INSTALL_TARGET_PROCESSES = Manga3

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Manga3

Manga3_FILES = main.m \
	AppDelegate.m \
	APIClient.m \
	ImageLoader.m \
	SearchViewController.m \
	FilterSheetViewController.m \
	TagFilterViewController.m \
	MangaDetailViewController.m \
	ReaderViewController.m \
	SettingsViewController.m \
	LanguageSettingsViewController.m \
	LibraryStore.m \
	DownloadManager.m \
	ProfilePickerViewController.m \
	OnboardingViewController.m \
	ProfileEditViewController.m \
	ContentFilterViewController.m \
	ChapterPickerViewController.m \
	LibraryViewController.m \
	UpdatesViewController.m \
	HistoryViewController.m \
	ServerSetupViewController.m \
	MDIcon.m \
	MDLanguages.m \
	MDLocale.m \
	AppLanguageViewController.m
Manga3_FRAMEWORKS = UIKit CoreGraphics ImageIO CFNetwork SystemConfiguration
Manga3_CFLAGS = -fobjc-arc -fno-modules -Wno-deprecated-declarations -miphoneos-version-min=9.0
Manga3_CODESIGN_FLAGS = -S

include $(THEOS_MAKE_PATH)/application.mk

# O SDK 9.3 liga -fmodules depois dos CFLAGS. Os module maps desse SDK quebram neste clang.
MODULESFLAGS =
