ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = LocationSpoofer

LocationSpoofer_FILES = \
	Source/dylib_init.m \
	Source/LSHooking.m \
	Source/LocationSpoofer.m \
	Source/RouteSimulator.m \
	Source/RouteGeometry.c \
	Source/RouteMotion.c \
	Source/LSSpeed.c \
	Source/LSStick.c \
	Source/LSRecordLog.c \
	Source/LSTrackCodec.c \
	Source/LSTrackIO.m \
	Source/LSMapLinks.m \
	Source/LSPlusUnits.m \
	Source/LSPlusUI.m \
	Source/LSPlusMotion.m \
	Source/LSQuickSlots.m \
	Source/LSScheduler.m \
	Source/LSScheduleCenter.m \
	Source/LSScheduleEditor.m \
	Source/LSBackup.m \
	Source/LSRoutePlan.m \
	Source/LSRouteRecorder.m \
	Source/LSFloatingButton.m \
	Source/LSMiniPlayer.m \
	Source/LSJoystickView.m \
	Source/LSPlusActions.m \
	Source/BookmarksManager.m \
	Source/OverlayWindow.m \
	Source/MapPickerViewController.m \
	Source/MapPickerViewController+Route.m \
	Source/MapPickerViewController+RouteTools.m \
	Source/MapPickerViewController+Bookmarks.m \
	Source/PersistenceManager.m \
	Source/LSUpdateChecker.m \
	Source/LSRoadMatch.c \
	Source/LSRoadData.m \
	Source/LSManoeuvre.c \
	Source/LSPlaceVisit.m \
	Source/LSRouteArchive.m \
	Source/LSRoute.m \
	Source/LSRouteStore.m \
	Source/LSRealLocation.m \
	Source/LSPlaceNames.m \
	Source/LSMotionActivityHook.m \
	Source/LSCrashGuard.m \
	Source/LSPlusRoadLookup.m \
	Source/LSPlusRoadSnap.m \

LocationSpoofer_CFLAGS = -fobjc-arc -Wall -Wextra -ISource
LocationSpoofer_FRAMEWORKS = Foundation UIKit CoreLocation CoreMotion MapKit CoreGraphics QuartzCore GameController UniformTypeIdentifiers
LocationSpoofer_LDFLAGS = -install_name @rpath/LocationSpoofer.dylib -Wl,-segalign,0x4000 -Wl,-undefined,dynamic_lookup -lm

include $(THEOS)/makefiles/library.mk
