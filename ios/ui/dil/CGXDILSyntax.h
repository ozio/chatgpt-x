#import <Foundation/Foundation.h>

// Parser for the JavaScript subset used by model_dil_v2 scripts. The tree is a
// set of plain C structs owned by a CGXDILProgram; nodes are never freed
// individually.

typedef enum {
    CGXDILNodeLiteral = 1,      // value: NSString, NSNumber, NSNull, undefined
    CGXDILNodeTemplate,         // items: quasis (Literal) and expressions, interleaved
    CGXDILNodeIdentifier,       // value: interned name
    CGXDILNodeThis,
    CGXDILNodeArray,            // items: elements (Spread, Hole or expression)
    CGXDILNodeHole,
    CGXDILNodeObject,           // items: Property or Spread
    CGXDILNodeProperty,         // a: key (Literal string or computed expression), b: value; flags: computed, shorthand-default
    CGXDILNodeFunction,         // items: params (patterns), a: body Block or expression; value: name; flags: arrow, expression body
    CGXDILNodeUnary,            // op, a
    CGXDILNodeUpdate,           // op (++/--), a; flags: prefix
    CGXDILNodeBinary,           // op, a, b
    CGXDILNodeLogical,          // op (&&, ||, ??), a, b
    CGXDILNodeConditional,      // a ? b : c
    CGXDILNodeAssign,           // op, a: target, b: value
    CGXDILNodeSequence,         // items
    CGXDILNodeMember,           // a: object, value: name; flags: optional
    CGXDILNodeIndex,            // a: object, b: key; flags: optional
    CGXDILNodeCall,             // a: callee, items: arguments; flags: optional
    CGXDILNodeNew,              // a: callee, items: arguments
    CGXDILNodeSpread,           // a
    CGXDILNodeChain,            // a: an optional chain; short-circuits to undefined
    CGXDILNodeArrayPattern,     // items: element patterns or NULL holes; d: rest
    CGXDILNodeObjectPattern,    // items: Property (a: key, b: pattern); d: rest
    CGXDILNodeDefault,          // a: target pattern, b: default value
    CGXDILNodeVar,              // op: declaration kind; items: Declarator
    CGXDILNodeDeclarator,       // a: pattern, b: initialiser or NULL
    CGXDILNodeFunctionDecl,     // a: Function
    CGXDILNodeReturn,           // a or NULL
    CGXDILNodeIf,               // a: test, b: then, c: else
    CGXDILNodeFor,              // a: init, b: test, c: update, d: body
    CGXDILNodeForOf,            // op: of/in; a: Var (one declarator, no init) or target; b: iterable; d: body
    CGXDILNodeWhile,            // a: test, d: body
    CGXDILNodeDoWhile,          // a: test, d: body
    CGXDILNodeBreak,
    CGXDILNodeContinue,
    CGXDILNodeThrow,            // a
    CGXDILNodeTry,              // a: block, b: catch pattern or NULL, c: catch block or NULL, d: finally block or NULL
    CGXDILNodeBlock,            // items; flags: has lexical declarations
    CGXDILNodeExpression,       // a
    CGXDILNodeEmpty,
    CGXDILNodeSwitch,           // a: discriminant, items: Case
    CGXDILNodeCase,             // a: test or NULL for default, items: statements
    CGXDILNodeProgram           // items
} CGXDILNodeKind;

// Operators and punctuators; also the `op` of a node.
typedef enum {
    CGXDILOpNone = 0,
    CGXDILOpLBrace, CGXDILOpRBrace, CGXDILOpLParen, CGXDILOpRParen, CGXDILOpLBracket, CGXDILOpRBracket,
    CGXDILOpSemicolon, CGXDILOpComma, CGXDILOpDot, CGXDILOpEllipsis, CGXDILOpQuestion, CGXDILOpOptional,
    CGXDILOpColon, CGXDILOpArrow,
    CGXDILOpLess, CGXDILOpGreater, CGXDILOpLessEqual, CGXDILOpGreaterEqual,
    CGXDILOpEqual, CGXDILOpNotEqual, CGXDILOpStrictEqual, CGXDILOpStrictNotEqual,
    CGXDILOpPlus, CGXDILOpMinus, CGXDILOpStar, CGXDILOpSlash, CGXDILOpPercent, CGXDILOpPower,
    CGXDILOpIncrement, CGXDILOpDecrement,
    CGXDILOpShiftLeft, CGXDILOpShiftRight, CGXDILOpShiftRightUnsigned,
    CGXDILOpBitAnd, CGXDILOpBitOr, CGXDILOpBitXor, CGXDILOpNot, CGXDILOpBitNot,
    CGXDILOpAnd, CGXDILOpOr, CGXDILOpNullish,
    CGXDILOpAssign, CGXDILOpPlusAssign, CGXDILOpMinusAssign, CGXDILOpStarAssign, CGXDILOpSlashAssign,
    CGXDILOpPercentAssign, CGXDILOpPowerAssign, CGXDILOpShiftLeftAssign, CGXDILOpShiftRightAssign,
    CGXDILOpShiftRightUnsignedAssign, CGXDILOpBitAndAssign, CGXDILOpBitOrAssign, CGXDILOpBitXorAssign,
    CGXDILOpAndAssign, CGXDILOpOrAssign, CGXDILOpNullishAssign,
    // keyword operators
    CGXDILOpTypeof, CGXDILOpVoid, CGXDILOpDelete, CGXDILOpIn, CGXDILOpInstanceof, CGXDILOpOf,
    // declaration kinds
    CGXDILOpVar, CGXDILOpLet, CGXDILOpConst
} CGXDILOp;

enum {
    CGXDILFlagOptional = 1 << 0,
    CGXDILFlagComputed = 1 << 1,
    CGXDILFlagArrow = 1 << 2,
    CGXDILFlagExpressionBody = 1 << 3,
    CGXDILFlagPrefix = 1 << 4,
    CGXDILFlagLexical = 1 << 5,
    CGXDILFlagShorthandDefault = 1 << 6,
    CGXDILFlagMethod = 1 << 7
};

typedef struct CGXDILNode CGXDILNode;
struct CGXDILNode {
    unsigned short kind;
    unsigned short op;
    unsigned int flags;
    CGXDILNode *a, *b, *c, *d;
    CGXDILNode **items;
    unsigned int count;
    unsigned int pos;  // offset in the source, for messages
    id value;          // retained by the program
};

@interface CGXDILProgram : NSObject
// Returns nil and sets *error when the source does not parse.
+ (CGXDILProgram *)programWithSource:(NSString *)source error:(NSString **)error;
@property (nonatomic, readonly) CGXDILNode *root;
// "line:column" for a source offset.
- (NSString *)locationOf:(unsigned int)position;
@end

// Lowest stack address the parser and interpreter may use on this thread.
uintptr_t CGXDILStackFloor(void);
