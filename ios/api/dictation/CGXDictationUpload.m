#import "CGXDictationUpload.h"
#import "../CGXAPISchema.h"
#include <stdint.h>

static id Fail(NSError**e,NSString*code){if(e)*e=CGXAPIError(code,@"none");return nil;}
static BOOL Text(id v,NSUInteger n){return[v isKindOfClass:NSString.class]&&[v length]&&[v length]<=n&&[v rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;}
static uint16_t U16(const unsigned char*p){return(uint16_t)(p[0]|p[1]<<8);}
static uint32_t U32(const unsigned char*p){return(uint32_t)p[0]|(uint32_t)p[1]<<8|(uint32_t)p[2]<<16|(uint32_t)p[3]<<24;}
NSDictionary*CGXDictationWAVInfo(NSData*d,NSError**error){
 if(error)*error=nil;if(![d isKindOfClass:NSData.class]||d.length<44||d.length>8*1024*1024)return Fail(error,@"unsupported_media");const unsigned char*p=d.bytes;NSUInteger length=d.length;
 if(memcmp(p,"RIFF",4)||memcmp(p+8,"WAVE",4)||(uint64_t)U32(p+4)+8!=length)return Fail(error,@"unsupported_media");BOOL fmt=NO,data=NO;NSUInteger bytes=0,at=12,chunks=0;
 while(at<length){if(++chunks>128||length-at<8)return Fail(error,@"unsupported_media");uint32_t n=U32(p+at+4);NSUInteger body=at+8;if(n>length-body)return Fail(error,@"unsupported_media");
  if(!memcmp(p+at,"fmt ",4)){if(fmt||n<16||U16(p+body)!=1||U16(p+body+2)!=1||U32(p+body+4)!=16000||U32(p+body+8)!=32000||U16(p+body+12)!=2||U16(p+body+14)!=16)return Fail(error,@"unsupported_media");fmt=YES;}
  if(!memcmp(p+at,"data",4)){if(data||!n||(n&1)||n/2>60*16000)return Fail(error,@"unsupported_media");data=YES;bytes=n;}
  if((NSUInteger)n+(n&1)>length-body)return Fail(error,@"unsupported_media");at=body+n+(n&1);
 }
 if(!fmt||!data)return Fail(error,@"unsupported_media");return @{@"bytes":@(length),@"frames":@(bytes/2),@"durationMS":@((bytes/2)*1000/16000),@"sampleRate":@16000,@"channels":@1,@"bits":@16};
}
NSURLRequest*CGXDictationTranscriptionRequest(NSData*d,NSString*boundary,NSError**error){
 if(!CGXDictationWAVInfo(d,error))return nil;if(!Text(boundary,70)||boundary.length<16||[boundary rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"]invertedSet]].location!=NSNotFound)return Fail(error,@"invalid_request");
 NSData*needle=[boundary dataUsingEncoding:NSASCIIStringEncoding];if([d rangeOfData:needle options:0 range:NSMakeRange(0,d.length)].location!=NSNotFound)return Fail(error,@"invalid_request");
 NSMutableData*body=[NSMutableData dataWithData:[[NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"file\"; filename=\"recording.wav\"\r\nContent-Type: audio/wav\r\n\r\n",boundary]dataUsingEncoding:NSASCIIStringEncoding]];[body appendData:d];[body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n",boundary]dataUsingEncoding:NSASCIIStringEncoding]];
 NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://chatgpt.com/backend-api/transcribe"]];r.HTTPMethod=@"POST";r.HTTPBody=body;[r setValue:[@"multipart/form-data; boundary="stringByAppendingString:boundary]forHTTPHeaderField:@"Content-Type"];return[[r copy]autorelease];
}
