#import "CGXWebSocketWire.h"
#import <CommonCrypto/CommonDigest.h>
#import <Security/SecRandom.h>
static id Fail(NSError **e,NSString *code){if(e)*e=CGXAPIError(code,@"none");return nil;}
static BOOL Text(id v,NSUInteger n,BOOL empty){return [v isKindOfClass:NSString.class]&&[v length]<=n&&(empty||[v length]>0);}
NSString *CGXEncodeBase64(NSData *d){if(![d isKindOfClass:NSData.class]||d.length>65536)return nil;static const char table[]="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";const unsigned char*p=d.bytes;NSMutableData*out=[NSMutableData dataWithLength:4*((d.length+2)/3)];char*q=out.mutableBytes;for(NSUInteger i=0,j=0;i<d.length;i+=3){unsigned long a=p[i],b=i+1<d.length?p[i+1]:0,c=i+2<d.length?p[i+2]:0;q[j++]=table[a>>2];q[j++]=table[((a&3)<<4)|(b>>4)];q[j++]=i+1<d.length?table[((b&15)<<2)|(c>>6)]:'=';q[j++]=i+2<d.length?table[c&63]:'=';}return[[[NSString alloc]initWithData:out encoding:NSASCIIStringEncoding]autorelease];}
NSString *CGXWebSocketExpectedAccept(NSString *key){if(!Text(key,24,NO)||key.length!=24)return nil;NSData*d=[[key stringByAppendingString:@"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"]dataUsingEncoding:NSASCIIStringEncoding];unsigned char b[CC_SHA1_DIGEST_LENGTH];CC_SHA1(d.bytes,(CC_LONG)d.length,b);return CGXEncodeBase64([NSData dataWithBytes:b length:sizeof(b)]);}
static BOOL CloseCode(NSUInteger n){return(n>=1000&&n<=1014&&n!=1004&&n!=1005&&n!=1006)||(n>=3000&&n<=4999);}
NSData *CGXWebSocketFrameWithMask(NSUInteger op,NSData *payload,NSData *mask,NSError **error){
 if(![@[@1,@8,@9,@10]containsObject:@(op)]||![payload isKindOfClass:NSData.class]||payload.length>32768||mask.length!=4||((op&8)&&payload.length>125))return Fail(error,@"invalid_request");NSMutableData*r=[NSMutableData data];unsigned char h[4]={(unsigned char)(0x80|op),(unsigned char)(0x80|(payload.length<126?payload.length:126)),(unsigned char)(payload.length>>8),(unsigned char)payload.length};[r appendBytes:h length:payload.length<126?2:4];[r appendData:mask];NSMutableData*masked=[[payload mutableCopy]autorelease];unsigned char*p=masked.mutableBytes;const unsigned char*m=mask.bytes;for(NSUInteger i=0;i<masked.length;i++)p[i]^=m[i%4];[r appendData:masked];return r;
}
NSData *CGXWebSocketMaskedFrame(NSUInteger op,NSData *payload,NSError **error){unsigned char m[4];if(SecRandomCopyBytes(kSecRandomDefault,4,m)!=0)return Fail(error,@"unavailable");return CGXWebSocketFrameWithMask(op,payload,[NSData dataWithBytes:m length:4],error);}
@implementation CGXWebSocketFrameReader
- (id)init{if((self=[super init])){_buffer=[NSMutableData new];_fragment=[NSMutableData new];}return self;}
- (NSArray *)append:(NSData *)bytes error:(NSError **)error{
 if(![bytes isKindOfClass:NSData.class]||bytes.length>65536||_buffer.length+bytes.length>131072)return Fail(error,@"size_limit");if(_closed&&bytes.length)return Fail(error,@"unknown_wire_shape");[_buffer appendData:bytes];NSMutableArray*out=[NSMutableArray array];
 while(_buffer.length>=2){const unsigned char*p=_buffer.bytes;BOOL fin=(p[0]&0x80)!=0;NSUInteger op=p[0]&15,tag=p[1]&127,head=2;unsigned long long n=tag;if((p[0]&0x70)||(p[1]&0x80)||![@[@0,@1,@8,@9,@10]containsObject:@(op)])return Fail(error,@"unknown_wire_shape");if(tag==126){if(_buffer.length<4)break;n=((NSUInteger)p[2]<<8)|p[3];head=4;if(n<126)return Fail(error,@"unknown_wire_shape");}else if(tag==127){if(_buffer.length<10)break;n=0;for(NSUInteger i=2;i<10;i++)n=(n<<8)|p[i];head=10;if((p[2]&0x80)||n<=65535)return Fail(error,@"unknown_wire_shape");}if(n>65536||((op&8)&&(!fin||n>125)))return Fail(error,@"size_limit");if(_buffer.length<head+n)break;if(++_count>8192)return Fail(error,@"size_limit");NSData*payload=[NSData dataWithBytes:p+head length:(NSUInteger)n];[_buffer replaceBytesInRange:NSMakeRange(0,head+(NSUInteger)n)withBytes:NULL length:0];
  if(op==8){if(n==1)return Fail(error,@"unknown_wire_shape");if(n>=2){const unsigned char*c=payload.bytes;NSUInteger code=((NSUInteger)c[0]<<8)|c[1];NSData*reason=[payload subdataWithRange:NSMakeRange(2,(NSUInteger)n-2)];if(!CloseCode(code)||![[[NSString alloc]initWithData:reason encoding:NSUTF8StringEncoding]autorelease])return Fail(error,@"unknown_wire_shape");}[_fragment setLength:0];_fragmentOpcode=0;_closed=YES;[out addObject:@{@"kind":@"close",@"data":payload}];if(_buffer.length)return Fail(error,@"unknown_wire_shape");break;}
  if(op==9||op==10){[out addObject:@{@"kind":op==9?@"ping":@"pong",@"data":payload}];continue;}
  if(op==0){if(!_fragmentOpcode)return Fail(error,@"unknown_wire_shape");if(_fragment.length+payload.length>65536)return Fail(error,@"size_limit");[_fragment appendData:payload];if(fin){payload=[NSData dataWithData:_fragment];[_fragment setLength:0];_fragmentOpcode=0;}else continue;}
  else{if(_fragmentOpcode)return Fail(error,@"unknown_wire_shape");if(!fin){_fragmentOpcode=op;[_fragment setData:payload];continue;}}
  NSString*s=[[[NSString alloc]initWithData:payload encoding:NSUTF8StringEncoding]autorelease];if(!s)return Fail(error,@"unknown_wire_shape");[out addObject:@{@"kind":@"text",@"data":payload}];
 }return out;
}
- (void)dealloc{[_buffer release];[_fragment release];[super dealloc];}
@end
