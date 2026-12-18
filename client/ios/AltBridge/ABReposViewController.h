#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface ABReposViewController : UITableViewController
- (void)reloadData;
@end

@interface ABImportViewController : UIViewController
@property (nonatomic, copy, nullable) void (^onImport)(NSString *text, BOOL replace);
@end

NS_ASSUME_NONNULL_END
