#import <Foundation/Foundation.h>

// auth Interaction DTO → {"phase": idle|interactive|complete|cancelled|failed, "text": localized or ""}.
NSDictionary *CGXSignInNotice(NSDictionary *interaction);
