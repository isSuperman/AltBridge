#import <UIKit/UIKit.h>
#import "ABModels.h"

NS_ASSUME_NONNULL_BEGIN

@interface ABAppDetailViewController : UITableViewController
- (instancetype)initWithApp:(ABSourceApp *)app;
@end

NS_ASSUME_NONNULL_END
