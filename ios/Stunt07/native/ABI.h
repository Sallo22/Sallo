// Minimal public Objective-C declarations for cross compilation without Apple SDK.
// Do not use in the Xcode target.
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((id)0)
typedef _Bool BOOL;
typedef struct CGPoint {double x,y;} CGPoint;
typedef struct CGSize {double width,height;} CGSize;
typedef struct CGRect {CGPoint origin;CGSize size;} CGRect;
#define CGRectZero ((CGRect){0})
@class NSURL, NSString, NSDictionary, UIApplication;
__attribute__((objc_root_class))
@interface NSObject
+ (instancetype)new;
+ (instancetype)alloc;
+ (Class)class;
@end
@interface NSURL:NSObject
- (NSURL*)URLByDeletingLastPathComponent;
@end
@interface UIResponder:NSObject @end
@interface UIView:UIResponder @end
@interface UIViewController:UIResponder
@property(strong) UIView *view;
@end
@interface UIScreen:NSObject
+ (UIScreen*)mainScreen;
@property(readonly) CGRect bounds;
@end
@interface UIWindow:UIView
- (instancetype)initWithFrame:(CGRect)frame;
@property(strong) UIViewController *rootViewController;
- (void)makeKeyAndVisible;
@end
@protocol UIApplicationDelegate @end
@interface NSBundle:NSObject
+ (NSBundle*)mainBundle;
- (NSURL*)URLForResource:(NSString*)name withExtension:(NSString*)ext;
@end
@interface UIScrollView:UIView
@property BOOL scrollEnabled;
@property long contentInsetAdjustmentBehavior;
@end
enum { UIScrollViewContentInsetAdjustmentNever=2 };
@protocol WKNavigationDelegate @end
@interface WKWebViewConfiguration:NSObject @end
@interface WKWebView:UIView
- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration*)config;
@property(readonly) UIScrollView *scrollView;
@property(weak) id<WKNavigationDelegate> navigationDelegate;
- (id)loadFileURL:(NSURL*)url allowingReadAccessToURL:(NSURL*)access;
- (id)reload;
@end
extern NSString *NSStringFromClass(Class);
extern int UIApplicationMain(int,char**,NSString*,NSString*);
