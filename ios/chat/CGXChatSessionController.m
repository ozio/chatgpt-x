// "Account": one grouped table that grows with the stage, as in the prototype.
// Every row is real in this build: session restore/renew/login (10), log out (9),
// text size (8), appearance (7) and the stage itself. Rows for features this
// build cannot perform are not shown.
#import "../screens/account/CGXAccountSettings.h"
#import "../screens/conversation-catalog/CGXConversationArchive.h"
#import "../screens/library/CGXRemoteLibrary.h"
#import "../screens/projects/CGXConversationProjects.h"
#import "../localization/CGXLocalization.h"
#import "CGXInstalledState.h"
#import "CGXChatSessionController.h"
#import "CGXChatUIState.h"
#import "CGXChatScreens.h"
#import "../screens/account/CGXAccountFeatureNavigation.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXLampView.h"
#import "CGXButton.h"
#import "CGXHUD.h"
#import "CGXAccountHeaderView.h"
#import "CGXFormViewController.h"
#import "../screens/common/CGXChatDrawerExtensions.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

typedef enum { CGXRowStatus, CGXRowRenewal, CGXRowRenew, CGXRowRestore, CGXRowSignIn, CGXRowTextSize, CGXRowAppearance, CGXRowDrawer, CGXRowSource } CGXAccountRow;

@interface CGXChatSessionController()<UIActionSheetDelegate>{id<CGXChatUIHost> _host;NSDictionary*_summary;NSString*_notice;NSArray*_sections;UIView*_footer;CGXAPICore*_core;NSDictionary*_profile;}
@end

NSString *CGXChatAccountDisplayName(NSDictionary *profile){NSString*n=profile[@"name"];return [n isKindOfClass:NSString.class]&&n.length?n:([profile[@"email"]isKindOfClass:NSString.class]&&[profile[@"email"]length]?profile[@"email"]:nil);}
NSString *CGXChatAccountInitials(NSDictionary *profile){
 // First letters of the name's words (letters/digits only), else the e-mail's first letter.
 NSMutableString*s=[NSMutableString string];NSString*name=[profile[@"name"]isKindOfClass:NSString.class]?profile[@"name"]:nil;
 for(NSString*w in [name componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]){if(!w.length||![NSCharacterSet.alphanumericCharacterSet characterIsMember:[w characterAtIndex:0]])continue;[s appendString:[[w substringWithRange:[w rangeOfComposedCharacterSequenceAtIndex:0]]uppercaseString]];if(s.length>=2)break;}
 NSString*email=[profile[@"email"]isKindOfClass:NSString.class]?profile[@"email"]:nil;
 if(!s.length&&email.length&&[NSCharacterSet.alphanumericCharacterSet characterIsMember:[email characterAtIndex:0]])[s appendString:[[email substringWithRange:[email rangeOfComposedCharacterSequenceAtIndex:0]]uppercaseString]];
 return s.length?s:@"C";
}

#pragma mark - Side menu visibility (local, per iPhone)

NSString *const CGXChatDrawerVisibilityChanged=@"CGXChatDrawerVisibilityChanged";
// Order follows the drawer. Everyday destinations are shown by default; the rest
// start hidden and are turned on here.
NSArray *CGXChatDrawerOptionalEntries(void){
 return @[@{@"key":@"library",@"title":CGXL(@"Library"),@"glyph":@"library",@"tile":@(CGXTileGreen),@"shown":@YES},
          @{@"key":@"projects",@"title":CGXL(@"Projects"),@"glyph":@"folder",@"tile":@(CGXTileBlue),@"shown":@YES},
          @{@"key":@"archive",@"title":CGXL(@"Archive (collection)"),@"glyph":@"archive",@"tile":@(CGXTileGraphite),@"shown":@NO},
          @{@"key":@"gpts",@"title":CGXL(@"GPT"),@"glyph":@"gpt",@"tile":@(CGXTileTeal),@"shown":@YES},
          @{@"key":@"tasks",@"title":CGXL(@"Tasks"),@"glyph":@"clock",@"tile":@(CGXTileOrange),@"shown":@NO},
          @{@"key":@"locked",@"title":CGXL(@"Locked chats"),@"glyph":@"lock",@"tile":@(CGXTileGraphite),@"shown":@NO},
          @{@"key":@"images",@"title":CGXL(@"Images"),@"glyph":@"images",@"tile":@(CGXTilePurple),@"shown":@YES},
          @{@"key":@"codex",@"title":CGXL(@"Codex"),@"glyph":@"terminal",@"tile":@(CGXTileDark),@"shown":@NO}];
}
BOOL CGXChatDrawerShows(NSString *key){
 NSDictionary*stored=[NSUserDefaults.standardUserDefaults dictionaryForKey:CGXDrawerVisibilityPreferenceKey];id v=stored[CGXDrawerEntryPreferenceKey(key)?:@""];
 if([v isKindOfClass:NSNumber.class])return[v boolValue];
 for(NSDictionary*e in CGXChatDrawerOptionalEntries())if([e[@"key"]isEqual:key])return[e[@"shown"]boolValue];
 return YES; // not an optional destination
}
void CGXChatDrawerSetShows(NSString *key, BOOL shown){
 if(!key.length)return;NSMutableDictionary*d=[NSMutableDictionary dictionaryWithDictionary:[NSUserDefaults.standardUserDefaults dictionaryForKey:CGXDrawerVisibilityPreferenceKey]?:@{}];
 d[CGXDrawerEntryPreferenceKey(key)]=@(shown);[NSUserDefaults.standardUserDefaults setObject:d forKey:CGXDrawerVisibilityPreferenceKey];[NSUserDefaults.standardUserDefaults synchronize];
 [NSNotificationCenter.defaultCenter postNotificationName:CGXChatDrawerVisibilityChanged object:nil];
}
// Destinations this build and account can open (the same checks the drawer makes).
static NSArray *CGXDrawerAvailableEntries(CGXAPICore *core,id<CGXChatUIHost> host){
 NSMutableSet*keys=[NSMutableSet set];
 if(core){if(CGXRemoteLibraryAvailable(core))[keys addObject:@"library"];if(CGXProjectsAvailable(core))[keys addObject:@"projects"];if(CGXConversationArchiveAvailable(core))[keys addObject:@"archive"];
  for(NSDictionary*e in [CGXDrawerEntries(core) arrayByAddingObjectsFromArray:CGXChatDrawerExtensionEntries(core)])[keys addObject:e[@"key"]];}
 if([host respondsToSelector:@selector(chatCodexAvailable)]&&[host chatCodexAvailable])[keys addObject:@"codex"];
 NSMutableArray*out=[NSMutableArray array];for(NSDictionary*e in CGXChatDrawerOptionalEntries())if([keys containsObject:e[@"key"]])[out addObject:e];return out;
}

@interface CGXChatDrawerSettingsController:CGXFormViewController<CGXFormDelegate>{NSArray*_entries;}
@end
@implementation CGXChatDrawerSettingsController
- (id)initWithEntries:(NSArray*)entries{if((self=[super initWithStyle:UITableViewStyleGrouped])){_entries=[entries copy];self.title=CGXL(@"Side menu");self.delegate=self;}return self;}
- (void)viewDidLoad{[super viewDidLoad];self.tableView.accessibilityIdentifier=@"chat.settings.drawer";[self render];}
- (void)render{
 NSMutableArray*rows=[NSMutableArray array];
 for(NSDictionary*e in _entries){CGXFormRow*r=[CGXFormRow rowWithKind:CGXFormRowSwitch title:e[@"title"]];r.glyph=e[@"glyph"];r.tile=(CGXTileColor)[e[@"tile"]intValue];r.on=CGXChatDrawerShows(e[@"key"]);r.userInfo=e[@"key"];r.identifier=[@"chat.settings.drawer." stringByAppendingString:e[@"key"]];[rows addObject:r];}
 CGXFormSection*s=[CGXFormSection sectionWithTitle:CGXL(@"Show in the menu")rows:rows];s.footer=CGXL(@"New chat and your chats are always in the menu. A hidden section keeps its content; turn it on here to bring it back.");
 self.sections=@[s];
}
- (void)form:(CGXFormViewController*)f didToggleRow:(CGXFormRow*)row{(void)f;CGXChatDrawerSetShows(row.userInfo,row.on);[self render];}
- (void)dealloc{[_entries release];[super dealloc];}
@end

@implementation CGXChatSessionController
@synthesize core=_core;
- (id)initWithHost:(id<CGXChatUIHost>)host summary:(NSDictionary*)summary{
 if((self=[super initWithStyle:UITableViewStyleGrouped])){_host=host;_summary=[summary copy];self.title=CGXL(@"Account");
  for(NSString*n in @[CGXThemeAppearanceDidChangeNotification,CGXThemeTextSizeDidChangeNotification])[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:)name:n object:nil];}
 return self;
}
- (void)viewDidLoad{[super viewDidLoad];self.tableView.accessibilityIdentifier=@"chat.session.table";[CGXTheme styleGroupedTableView:self.tableView];[self rebuild];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self rebuild];}
- (void)changed:(NSNotification*)n{(void)n;if(self.isViewLoaded){[CGXTheme styleGroupedTableView:self.tableView];[self rebuild];}}
- (void)applySessionSummary:(NSDictionary*)summary{[_summary release];_summary=[summary copy];[_notice release];_notice=nil;[self rebuild];}
- (void)applyAccountProfile:(NSDictionary*)profile{if(profile==_profile||[profile isEqual:_profile])return;[_profile release];_profile=[profile copy];[self rebuild];}
- (void)showSessionError:(NSError*)error{[_notice release];_notice=[CGXChatErrorText(error)copy];[self rebuild];}
- (BOOL)busy{return[_summary[@"state"]isEqual:@"validating"];}
- (BOOL)auth{return[_summary[@"authenticated"]boolValue];}

- (void)rebuild{
 NSMutableArray*s=[NSMutableArray array];
 NSMutableArray*session=[NSMutableArray arrayWithObjects:@(CGXRowStatus),nil];if([self auth])[session addObject:@(CGXRowRenewal)];
 [session addObject:@([self auth]?CGXRowRenew:CGXRowSignIn)];[session addObject:@(CGXRowRestore)];
 [s addObject:@{@"title":CGXL(@"Session"),@"footer":_notice?:CGXL(@"Your login and saved session stay on this iPhone."),@"rows":session}];
 // Account screens whose reads or local work this build can run; they
 // replace the plain appearance row with the stored preference (light / dark).
 NSArray*settingsEntries=CGXAccountSettingsEntries(_core);/* local preferences work signed out; account screens need the session (below) */BOOL theme=NO;for(NSDictionary*e in settingsEntries)if([e[@"key"]isEqual:@"appearance"])theme=YES;
 NSMutableArray*chat=[NSMutableArray array];[chat addObject:@(CGXRowTextSize)];if(!theme)[chat addObject:@(CGXRowAppearance)];
 for(NSDictionary*e in settingsEntries)if([@[@"appearance",@"language",@"storage"]containsObject:e[@"key"]])[chat addObject:e];
 if(CGXDrawerAvailableEntries(_core,_host).count)[chat addObject:@(CGXRowDrawer)];
 if(chat.count)[s addObject:@{@"title":CGXL(@"Chat"),@"rows":chat}];
 NSMutableArray*account=[NSMutableArray array];for(NSDictionary*e in settingsEntries)if(![@[@"appearance",@"language",@"storage"]containsObject:e[@"key"]])[account addObject:e];
 if([self auth])[account addObjectsFromArray:CGXAccountEntries(_core)]; // Granted reads only
 if(account.count&&[self auth])[s addObject:@{@"title":CGXL(@"Account settings"),@"rows":account}];
 NSDictionary*info=NSBundle.mainBundle.infoDictionary;
 [s addObject:@{@"title":CGXL(@"About"),@"footer":[NSString stringWithFormat:CGXL(@"ChatGPT X %@ (build %@). Unofficial app, not affiliated with OpenAI."),info[@"CFBundleShortVersionString"]?:@"1.0",info[@"CFBundleVersion"]?:@"1"],@"rows":@[@(CGXRowSource)]}];
 [_sections release];_sections=[s copy];
 if(self.isViewLoaded){self.tableView.tableHeaderView=[self header];self.tableView.tableFooterView=[self footer];[self.tableView reloadData];}
}

- (UIView*)header{
 // Name and e-mail come from the session's /me check (kept with the session on this iPhone);
 // without them the header names the account and shows the real session state. No plan read.
 CGFloat w=self.tableView.bounds.size.width?:320;CGXAccountHeaderView*h=[[[CGXAccountHeaderView alloc]initWithFrame:CGRectZero]autorelease];
 NSString*name=CGXChatAccountDisplayName(_profile),*email=_profile[@"name"]?_profile[@"email"]:nil;
 h.name=name?:CGXL(@"ChatGPT account");h.initials=CGXChatAccountInitials(_profile);
 h.email=email?:([self busy]?CGXL(@"Checking session…"):[self auth]?CGXL(@"Session active on this iPhone"):CGXL(@"Login required"));h.planTitle=nil;
 h.frame=CGRectMake(0,0,w,[h heightForWidth:w]);h.accessibilityIdentifier=@"chat.account.header";return h;
}
- (UIView*)footer{
 if(![self auth])return[[[UIView alloc]initWithFrame:CGRectMake(0,0,10,10)]autorelease];
 CGFloat w=self.tableView.bounds.size.width?:320;UIView*v=[[[UIView alloc]initWithFrame:CGRectMake(0,0,w,84)]autorelease];
 CGXButton*b=[CGXButton buttonWithStyle:CGXButtonStyleLargeRed title:CGXL(@"Log out of ChatGPT X")];b.frame=CGRectMake(10,10,w-20,44);b.enabled=![self busy];b.accessibilityIdentifier=@"chat.session.sign_out";[b addTarget:self action:@selector(confirmSignOut)forControlEvents:UIControlEventTouchUpInside];[v addSubview:b];
 UILabel*n=[[[UILabel alloc]initWithFrame:CGRectMake(20,58,w-40,20)]autorelease];n.backgroundColor=UIColor.clearColor;n.font=[UIFont systemFontOfSize:13];n.textAlignment=NSTextAlignmentCenter;n.textColor=[CGXTheme noteTextColor];n.shadowColor=[CGXTheme engravedShadowColor];n.shadowOffset=[CGXTheme engravedShadowOffset];n.text=CGXL(@"Other devices stay logged in.");[v addSubview:n];
 return v;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)t{(void)t;return (NSInteger)_sections.count;}
- (NSInteger)tableView:(UITableView*)t numberOfRowsInSection:(NSInteger)s{(void)t;return (NSInteger)[_sections[(NSUInteger)s][@"rows"]count];}
- (UIView*)tableView:(UITableView*)t viewForHeaderInSection:(NSInteger)s{return[CGXTheme groupedHeaderViewWithTitle:_sections[(NSUInteger)s][@"title"]width:t.bounds.size.width];}
- (CGFloat)tableView:(UITableView*)t heightForHeaderInSection:(NSInteger)s{(void)t;(void)s;return 44;}
- (UIView*)tableView:(UITableView*)t viewForFooterInSection:(NSInteger)s{
 NSString*text=_sections[(NSUInteger)s][@"footer"];if(!text)return nil;UILabel*l=[[[UILabel alloc]initWithFrame:CGRectZero]autorelease];l.backgroundColor=UIColor.clearColor;l.font=[UIFont systemFontOfSize:14];l.textColor=[CGXTheme noteTextColor];l.shadowColor=[CGXTheme engravedShadowColor];l.shadowOffset=[CGXTheme engravedShadowOffset];l.numberOfLines=0;l.textAlignment=NSTextAlignmentCenter;CGXLabelSetText(l,text);
 CGFloat w=t.bounds.size.width;CGFloat h=CGXMeasureText(text,l.font,w-40).height;UIView*v=[[[UIView alloc]initWithFrame:CGRectMake(0,0,w,h+16)]autorelease];l.frame=CGRectMake(20,6,w-40,h);[v addSubview:l];return v;
}
- (CGFloat)tableView:(UITableView*)t heightForFooterInSection:(NSInteger)s{NSString*text=_sections[(NSUInteger)s][@"footer"];return text?CGXMeasureText(text,[UIFont systemFontOfSize:14],t.bounds.size.width-40).height+16:1;}
- (id)itemAt:(NSIndexPath*)p{return _sections[(NSUInteger)p.section][@"rows"][(NSUInteger)p.row];}
- (CGXAccountRow)rowAt:(NSIndexPath*)p{id v=[self itemAt:p];return[v isKindOfClass:NSNumber.class]?(CGXAccountRow)[v intValue]:(CGXAccountRow)-1;}

- (UITableViewCell*)tableView:(UITableView*)t cellForRowAtIndexPath:(NSIndexPath*)p{
 UITableViewCell*cell=[t dequeueReusableCellWithIdentifier:@"account"];if(!cell)cell=[[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"account"]autorelease];
 NSInteger count=[self tableView:t numberOfRowsInSection:p.section];[CGXTheme styleGroupedCell:cell position:[CGXTheme positionForRow:p.row count:count]];
 cell.accessoryType=UITableViewCellAccessoryNone;cell.accessoryView=nil;cell.imageView.image=nil;cell.detailTextLabel.text=nil;cell.textLabel.textAlignment=NSTextAlignmentLeft;cell.textLabel.textColor=[CGXTheme inkColor];cell.selectionStyle=UITableViewCellSelectionStyleBlue;cell.userInteractionEnabled=YES;cell.accessibilityTraits=UIAccessibilityTraitStaticText;cell.accessibilityHint=nil;
 BOOL busy=[self busy];
 NSDictionary*entry=[self itemAt:p];
 if([entry isKindOfClass:NSDictionary.class]){cell.textLabel.text=entry[@"title"];cell.imageView.image=[CGXGlyph tileNamed:entry[@"glyph"]color:(CGXTileColor)[entry[@"tile"]intValue]size:29];cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
  cell.accessibilityIdentifier=[@"chat.settings." stringByAppendingString:entry[@"key"]];cell.accessibilityLabel=entry[@"title"];cell.accessibilityTraits=UIAccessibilityTraitButton;cell.accessibilityValue=nil;return cell;}
 switch([self rowAt:p]){
  case CGXRowStatus:{cell.textLabel.text=CGXL(@"Status");CGXLampView*lamp=[[[CGXLampView alloc]initWithDiameter:9]autorelease];lamp.state=busy?CGXLampBusy:[self auth]?CGXLampOK:CGXLampWarn;
   UILabel*v=[[[UILabel alloc]initWithFrame:CGRectZero]autorelease];v.backgroundColor=UIColor.clearColor;v.font=[UIFont systemFontOfSize:16];v.textColor=[CGXTheme linkColor];v.text=busy?CGXL(@"Checking session…"):[self auth]?CGXL(@"Active"):CGXL(@"Login required");[v sizeToFit];
   UIView*box=[[[UIView alloc]initWithFrame:CGRectMake(0,0,v.bounds.size.width+16,22)]autorelease];lamp.center=CGPointMake(4.5,11);v.frame=CGRectMake(16,0,v.bounds.size.width,22);[box addSubview:lamp];[box addSubview:v];cell.accessoryView=box;cell.selectionStyle=UITableViewCellSelectionStyleNone;
   cell.accessibilityIdentifier=@"chat.session.status";cell.accessibilityLabel=[NSString stringWithFormat:@"%@: %@",cell.textLabel.text,v.text];break;}
  case CGXRowRenewal:cell.textLabel.text=CGXL(@"Renewal");cell.detailTextLabel.text=[_summary[@"renewable"]boolValue]?CGXL(@"Available"):CGXL(@"Login later");cell.selectionStyle=UITableViewCellSelectionStyleNone;cell.accessibilityIdentifier=@"chat.session.renewal";break;
  case CGXRowRenew:cell.textLabel.text=CGXL(@"Check and renew");cell.textLabel.textAlignment=NSTextAlignmentCenter;cell.textLabel.textColor=busy?[CGXTheme secondaryInkColor]:[CGXTheme linkColor];cell.accessibilityIdentifier=@"chat.session.renew";cell.accessibilityTraits=UIAccessibilityTraitButton;break;
  case CGXRowSignIn:cell.textLabel.text=CGXL(@"Log in");cell.textLabel.textAlignment=NSTextAlignmentCenter;cell.textLabel.textColor=busy?[CGXTheme secondaryInkColor]:[CGXTheme linkColor];cell.accessibilityIdentifier=@"chat.session.sign_in";cell.accessibilityTraits=UIAccessibilityTraitButton;break;
  case CGXRowRestore:cell.textLabel.text=CGXL(@"Restore session");cell.textLabel.textAlignment=NSTextAlignmentCenter;cell.textLabel.textColor=busy?[CGXTheme secondaryInkColor]:[CGXTheme linkColor];cell.accessibilityIdentifier=@"chat.session.restore";cell.accessibilityTraits=UIAccessibilityTraitButton;break;
  case CGXRowTextSize:cell.textLabel.text=CGXL(@"Text size");cell.imageView.image=[CGXGlyph tileNamed:@"text" color:CGXTileGray size:29];cell.detailTextLabel.text=CGXTextSizeName([CGXTheme textSize]);cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;cell.accessibilityIdentifier=@"chat.settings.text_size";break;
  case CGXRowSource:cell.textLabel.text=CGXL(@"Source code on GitHub");cell.imageView.image=[CGXGlyph tileNamed:@"link" color:CGXTileDark size:29];cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;cell.accessibilityIdentifier=@"chat.session.source";cell.accessibilityTraits=UIAccessibilityTraitLink;break;
  case CGXRowDrawer:{NSArray*a=CGXDrawerAvailableEntries(_core,_host);NSUInteger n=0;for(NSDictionary*e in a)if(CGXChatDrawerShows(e[@"key"]))n++;cell.textLabel.text=CGXL(@"Side menu");cell.imageView.image=[CGXGlyph tileNamed:@"menu" color:CGXTileGray size:29];cell.detailTextLabel.text=[NSString stringWithFormat:CGXL(@"%lu of %lu"),(unsigned long)n,(unsigned long)a.count];cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;cell.accessibilityIdentifier=@"chat.session.drawer";cell.accessibilityTraits=UIAccessibilityTraitButton;break;}
  case CGXRowAppearance:cell.textLabel.text=CGXL(@"Appearance");cell.imageView.image=[CGXGlyph tileNamed:@"sun" color:CGXTileOrange size:29];cell.detailTextLabel.text=[CGXTheme isDark]?CGXL(@"Dark"):CGXL(@"Light");cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;cell.accessibilityIdentifier=@"chat.settings.appearance";break;
 }
 if(busy&&([self rowAt:p]==CGXRowRenew||[self rowAt:p]==CGXRowSignIn||[self rowAt:p]==CGXRowRestore)){cell.userInteractionEnabled=NO;cell.accessibilityTraits|=UIAccessibilityTraitNotEnabled;}
 if(!cell.accessibilityLabel||[self rowAt:p]!=CGXRowStatus){cell.accessibilityLabel=cell.textLabel.text;cell.accessibilityValue=cell.detailTextLabel.text;}
 return cell;
}
- (void)tableView:(UITableView*)t didSelectRowAtIndexPath:(NSIndexPath*)p{
 [t deselectRowAtIndexPath:p animated:YES];
 NSDictionary*entry=[self itemAt:p];
 if([entry isKindOfClass:NSDictionary.class]){UIViewController*c=CGXCreateAccountFeatureScreen(_core,entry[@"key"])?:CGXCreateAccountSettingsScreen(_core,entry[@"key"]);if(c)[self.navigationController pushViewController:c animated:YES];return;}
 switch([self rowAt:p]){
  case CGXRowRenew:[_host chatRenew];break;
  case CGXRowRestore:[_host chatRestore];break;
  case CGXRowSignIn:CGXChatSignIn(_host,_core,self.view.window?:self.view);break;
  case CGXRowTextSize:[self.navigationController pushViewController:(_core?CGXChatCreateTextSizeControllerWithCore(_core):CGXChatCreateTextSizeController()) animated:YES];break;
  case CGXRowSource:[UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/ozio/chatgpt-x"]];break;
  case CGXRowDrawer:[self.navigationController pushViewController:[[[CGXChatDrawerSettingsController alloc]initWithEntries:CGXDrawerAvailableEntries(_core,_host)]autorelease]animated:YES];break;
  case CGXRowAppearance:[self.navigationController pushViewController:[[[CGXChatChoiceController alloc]initWithTitle:CGXL(@"Appearance")options:@[CGXL(@"Light"),CGXL(@"Dark")]selected:[CGXTheme isDark]?1:0 footer:nil choose:^(NSUInteger i){CGXChatSetAppearance(i==1);}]autorelease]animated:YES];break;
  default:break;
 }
}
- (void)confirmSignOut{UIActionSheet*s=[[[UIActionSheet alloc]initWithTitle:CGXL(@"Log out of ChatGPT X on this iPhone? The session and recordings are removed from the device. Chats stay in your account.")delegate:self cancelButtonTitle:CGXL(@"Cancel")destructiveButtonTitle:CGXL(@"Log out")otherButtonTitles:nil]autorelease];[s showInView:self.view.window?:self.view];}
- (void)actionSheet:(UIActionSheet*)s clickedButtonAtIndex:(NSInteger)i{if(i==s.destructiveButtonIndex){[self.navigationController popToRootViewControllerAnimated:NO];[_host chatSignOut];}}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];[_summary release];[_notice release];[_sections release];[_footer release];[_core release];[_profile release];[super dealloc];}
@end
