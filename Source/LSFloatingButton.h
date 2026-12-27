// LSpoof+ v2.0 — Draggable neumorphic floating status button with long-press
// quick actions, edge tuck, progress ring and recording indicator.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LSPlusSessionMode) {
    LSPlusSessionModeOff = 0,
    LSPlusSessionModeHolding = 1,
    LSPlusSessionModeMoving = 2,
    LSPlusSessionModePaused = 3
};

@class LSFloatingButton;

@protocol LSFloatingButtonDelegate <NSObject>
- (void)floatingButtonDidTapOpen:(LSFloatingButton *)button;
- (void)floatingButton:(LSFloatingButton *)button didSelectAction:(NSString *)action;
@end

@interface LSFloatingButton : UIView

@property (nonatomic, weak, nullable) id<LSFloatingButtonDelegate> delegate;
@property (nonatomic, assign, readonly) LSPlusSessionMode mode;
@property (nonatomic, assign, readonly) BOOL isTucked;
@property (nonatomic, assign, readonly) BOOL isMenuOpen;
@property (nonatomic, assign) BOOL hasValidRoute;
@property (nonatomic, assign) BOOL hasResumeCheckpoint;
@property (nonatomic, assign) BOOL hasLastLocation;

- (void)updateWithMode:(LSPlusSessionMode)mode
              progress:(double)progress
           isRecording:(BOOL)isRecording
           waitingText:(nullable NSString *)waitingText;
/// Lightweight 10 Hz route progress update: never rebuilds styling or the menu.
- (void)updateProgress:(double)progress waitingText:(nullable NSString *)waitingText;
- (void)dissolveForPickerOpen;
- (void)reappearAfterPickerClose;
- (void)setTucked:(BOOL)tucked animated:(BOOL)animated;
- (void)closeMenu;
- (void)applySavedPosition;

@end

NS_ASSUME_NONNULL_END
