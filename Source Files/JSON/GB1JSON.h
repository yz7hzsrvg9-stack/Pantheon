//
//  GB1JSON.h
//  Pantheon
//
//  Hand-rolled JSON encoder/decoder. NSJSONSerialization does not
//  exist until Mac OS X 10.7 -- nowhere close to available on Tiger
//  -- so this class fills that gap using only Foundation classes
//  that have existed since 10.0/10.3: NSString, NSDictionary,
//  NSArray, NSNumber, NSNull.
//
//  Written in Objective-C 1.0 style throughout (no @property, no
//  fast enumeration) since those are Objective-C 2.0 features tied
//  to Leopard's compiler/runtime, unavailable in gcc-4.0 on Tiger.
//
//  Type mapping:
//    JSON object  <-> NSDictionary (keys are always NSString)
//    JSON array   <-> NSArray
//    JSON string  <-> NSString
//    JSON number  <-> NSNumber (integer -> numberWithLongLong:,
//                               fractional/exponent -> numberWithDouble:)
//    JSON true/false <-> NSNumber numberWithBool:
//    JSON null    <-> NSNull
//
//  IMPORTANT convention: since there is no reliable way to ask an
//  arbitrary NSNumber "were you created as a BOOL or an int", this
//  class treats any NSNumber whose -objCType is "c" (i.e. created
//  via +numberWithBool:) as a JSON boolean when encoding. This is
//  reliable as long as the codebase consistently uses
//  +numberWithBool: for actual booleans and +numberWithInt:/
//  +numberWithLongLong:/+numberWithDouble: for everything else --
//  which Pantheon does throughout.
//

#import <Foundation/Foundation.h>

@interface GB1JSON : NSObject
{
}

// Serializes a Foundation object graph (NSDictionary/NSArray at the
// root, containing NSString/NSNumber/NSNull/nested
// NSDictionary/NSArray) into a JSON-formatted NSString. Returns nil
// if the graph contains an object type that can't be represented in
// JSON.
+ (NSString *)stringify:(id)object;

// Parses UTF-8 encoded JSON bytes into a Foundation object graph.
// Returns nil on malformed JSON; if errorMessage is non-NULL, a
// human-readable description of what went wrong is placed there
// (autoreleased NSString, do not release it yourself).
+ (id)parseJSONData:(NSData *)jsonData error:(NSString **)errorMessage;

// Convenience wrapper -- encodes `jsonString` as UTF-8 and parses it.
+ (id)parseJSONString:(NSString *)jsonString error:(NSString **)errorMessage;

@end
