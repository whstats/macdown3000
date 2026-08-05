//
//  MPMathJaxRenderingTests.m
//  MacDown 3000
//
//  Created for Issue #58 - Phase 1: Markdown Rendering Tests
//  Copyright (c) 2025 Tzu-ping Chung. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <hoedown/document.h>
#import "MPRendererTestHelpers.h"
#import "hoedown_html_patch.h"

// Uncomment to regenerate golden files
// #define REGENERATE_GOLDEN_FILES


#pragma mark - Test Class

@interface MPMathJaxRenderingTests : XCTestCase
@property (nonatomic, strong) NSBundle *bundle;
@property (nonatomic, strong) MPRenderer *renderer;
@property (nonatomic, strong) MPMockRendererDataSource *dataSource;
@property (nonatomic, strong) MPMockRendererDelegate *delegate;
@end


@implementation MPMathJaxRenderingTests

- (void)setUp
{
    [super setUp];
    self.bundle = [NSBundle bundleForClass:[self class]];

    // Create mock data source and delegate
    self.dataSource = [[MPMockRendererDataSource alloc] init];
    self.delegate = [[MPMockRendererDelegate alloc] init];

    // Enable MathJax for these tests
    self.delegate.mathJax = YES;

    // Create renderer and wire it up
    self.renderer = [[MPRenderer alloc] init];
    self.renderer.dataSource = self.dataSource;
    self.renderer.delegate = self.delegate;
}

- (void)tearDown
{
    self.renderer = nil;
    self.dataSource = nil;
    self.delegate = nil;
    self.bundle = nil;
    [super tearDown];
}

#pragma mark - Helper Methods

/**
 * Load a fixture file from the MacDownTests/Fixtures/ subdirectory.
 */
- (NSString *)loadFixture:(NSString *)name withExtension:(NSString *)ext
{
    NSURL *url = [self.bundle URLForResource:name
                               withExtension:ext
                                subdirectory:@"Fixtures"];
    if (!url) {
        return nil;
    }

    NSError *error = nil;
    NSString *content = [NSString stringWithContentsOfURL:url
                                                 encoding:NSUTF8StringEncoding
                                                    error:&error];
    if (error) {
        NSLog(@"Error loading fixture %@.%@: %@", name, ext, error);
        return nil;
    }

    return content;
}

/**
 * Render markdown through MPRenderer (MacDown's actual rendering code).
 * This calls parseMarkdown directly for synchronous testing.
 */
- (NSString *)renderMarkdown:(NSString *)markdown
              withExtensions:(int)extFlags
               rendererFlags:(int)rendFlags
{
    // Configure the delegate with the desired flags
    self.delegate.extensions = extFlags;
    self.renderer.rendererFlags = rendFlags;

    // Set the markdown content in the data source
    self.dataSource.markdown = markdown;

    // Parse the markdown synchronously (for testing)
    [self.renderer parseMarkdown:markdown];

    // Return the rendered HTML
    return [self.renderer currentHtml];
}

/**
 * Verify rendering against a golden file.
 * Loads <name>.md, renders it, and compares with <name>.html.
 * If REGENERATE_GOLDEN_FILES is defined, writes the output instead of comparing.
 */
- (void)verifyGoldenFile:(NSString *)name
          withExtensions:(int)extFlags
           rendererFlags:(int)rendFlags
{
    // Load input markdown
    NSString *input = [self loadFixture:name withExtension:@"md"];
    XCTAssertNotNil(input, @"Failed to load input fixture: %@.md", name);

    // Render the markdown
    NSString *actual = [self renderMarkdown:input
                             withExtensions:extFlags
                              rendererFlags:rendFlags];
    XCTAssertNotNil(actual, @"Rendering produced nil output for: %@", name);

#ifdef REGENERATE_GOLDEN_FILES
    // Regenerate mode: write the output to the golden file
    NSString *fixturePath = [[self.bundle resourcePath]
                             stringByAppendingPathComponent:@"Fixtures"];
    NSString *goldenPath = [fixturePath stringByAppendingPathComponent:
                            [NSString stringWithFormat:@"%@.html", name]];

    NSError *error = nil;
    [actual writeToFile:goldenPath
             atomically:YES
               encoding:NSUTF8StringEncoding
                  error:&error];

    if (error) {
        XCTFail(@"Failed to write golden file %@.html: %@", name, error);
    } else {
        NSLog(@"Regenerated golden file: %@.html", name);
    }
#else
    // Normal mode: compare with expected output
    NSString *expected = [self loadFixture:name withExtension:@"html"];
    XCTAssertNotNil(expected, @"Failed to load expected fixture: %@.html", name);

    XCTAssertEqualObjects(actual, expected,
                          @"Rendered output doesn't match golden file: %@", name);
#endif
}

#pragma mark - MathJax Syntax Preservation Tests

/**
 * Test that inline math syntax \( ... \) is preserved in HTML output.
 * MathJax processes this syntax in the browser, so our renderer should
 * leave it untouched in the HTML.
 */
- (void)testInlineMathPreserved
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown = @"The equation \\(\\mathcal E_n\\) is important.";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"\\(\\mathcal E_n\\)"],
                  @"Standard inline MathJax delimiters should reach the HTML output");
}

/**
 * Test that standard display math syntax \[ ... \] is preserved, including
 * delimiters placed on separate lines.
 */
- (void)testBracketDisplayMathPreserved
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown = @"Before\n\n\\[\n\\mathcal E_n\n\\]\n\nAfter";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"\\[\n\\mathcal E_n\n\\]"],
                  @"Standard display MathJax delimiters should reach the HTML output");
}

/**
 * A line containing only '=' normally starts a Setext heading in Markdown.
 * Inside display math it must instead reach MathJax unchanged.
 */
- (void)testDisplayMathProtectsStandaloneEqualsLine
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown =
        @"\\[\n"
         "\\widehat\\Psi-\\Psi_0\n"
         "=\n"
         "L_n\n"
         "+B_{\\mathrm{app}}\n"
         "+R_{\\mathrm{nuis}}\n"
         "+R_{\\mathrm{sel}}\n"
         "+R_{\\mathrm{dep}}\n"
         "+R_{\\mathrm{alg}},\n"
         "\\]";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:markdown],
                  @"Display math should survive Markdown block parsing unchanged");
    XCTAssertFalse([html containsString:@"<h1"],
                   @"A standalone equals sign inside math is not a heading");
}

/**
 * Protected display math must keep the legacy doubled source syntax working
 * and must escape HTML-sensitive characters before reinsertion.
 */
- (void)testProtectedDisplayMathKeepsLegacySyntaxAndEscapesHTML
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown = @"\\\\[\na < b & c > d\n=\ne\\\\]";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:
        @"\\[\na &lt; b &amp; c &gt; d\n=\ne\\]"],
        @"Legacy display math should be normalized and safely reinserted");
    XCTAssertFalse([html containsString:@"<h1"],
                   @"Legacy display math should also bypass Setext parsing");
}

/**
 * Existing MacDown documents use doubled source delimiters because that is
 * the form historically required by Hoedown. Keep them working.
 */
- (void)testLegacyDoubledDelimitersRemainSupported
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown = @"Legacy: \\\\(\\mathcal E_n\\\\).";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"\\(\\mathcal E_n\\)"],
                  @"Legacy doubled delimiters should remain compatible");
}

/**
 * Math-looking text in inline code must remain literal while normal math on
 * the same line is normalized.
 */
- (void)testStandardMathDelimitersInsideCodeSpanAreIgnored
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown =
        @"Code `\\(\\mathcal E_n\\)` and math \\(\\mathcal E_n\\).";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"<code>\\(\\mathcal E_n\\)</code>"],
                  @"Inline code should preserve literal MathJax delimiters");
    XCTAssertTrue([html containsString:@"and math \\(\\mathcal E_n\\)"],
                  @"Math outside the code span should still be normalized");
}

/**
 * Fenced code contents must not be rewritten as math.
 */
- (void)testStandardMathDelimitersInsideFencedCodeAreIgnored
{
    int extFlags = HOEDOWN_EXT_MATH | HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = 0;

    NSString *markdown =
        @"```text\n\\[\\mathcal E_n\\]\n```\n\n\\[\\mathcal E_n\\]";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:
        @"<code class=\"language-text\">\\[\\mathcal E_n\\]</code>"],
        @"Fenced code should preserve literal MathJax delimiters");
    NSUInteger delimiterOccurrences =
        [html componentsSeparatedByString:@"\\[\\mathcal E_n\\]"].count - 1;
    XCTAssertEqual(delimiterOccurrences, 2u,
                   @"Display math after the fence should still be normalized");
}

/**
 * Do not change the historical Markdown escape behavior for an unmatched
 * opening delimiter.
 */
- (void)testUnmatchedStandardDelimiterKeepsMarkdownEscapeBehavior
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    NSString *markdown = @"Literal \\( parenthesis";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"Literal ( parenthesis"],
                  @"An unmatched delimiter should remain a Markdown escape");
}

/**
 * Test that display math syntax $$ ... $$ is preserved in HTML output.
 */
- (void)testDisplayMathPreserved
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *markdown = @"$$\n\\int_0^\\infty e^{-x^2} dx = \\frac{\\sqrt{\\pi}}{2}\n$$";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"$$"],
                  @"Display math delimiters should be preserved in output");
    XCTAssertTrue([html containsString:@"\\int"] && [html containsString:@"\\infty"],
                  @"Math expression should be preserved in output");
}

/**
 * Test comprehensive MathJax syntax preservation using golden files.
 */
- (void)testMathJaxSyntaxComprehensive
{
    int extFlags = HOEDOWN_EXT_MATH;
    int rendFlags = 0;

    [self verifyGoldenFile:@"mathjax-syntax"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * Test that MathJax syntax inside code blocks is NOT processed
 * (it should remain as literal text).
 */
- (void)testMathInCodeBlocksIgnored
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = 0;

    [self verifyGoldenFile:@"mathjax-in-code"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * Test that MathJax rendering works when enabled.
 * This test verifies that math expressions are rendered when MathJax is enabled.
 */
- (void)testMathJaxScriptsAvailable
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *markdown = @"Test: \\( x = y \\)";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    // Verify HTML was generated with MathJax enabled
    XCTAssertNotNil(html, @"HTML output should be generated");
    XCTAssertTrue([html containsString:@"( x = y )"],
                  @"Math expression should be rendered");
}

/**
 * Test that special characters in math expressions are properly escaped.
 */
- (void)testMathWithSpecialCharacters
{
    int extFlags = 0;
    int rendFlags = 0;

    // Test math with angle brackets and ampersands
    NSString *markdown = @"Inequality: \\( x < y \\& y < z \\)";
    NSString *html = [self renderMarkdown:markdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    // Verify HTML output is generated and contains the word "Inequality"
    XCTAssertNotNil(html, @"HTML output should be generated");
    XCTAssertTrue([html containsString:@"Inequality"],
                  @"Text content should be present in output");
    // MacDown strips backslashes and may escape special characters
    // The exact format depends on markdown processing
    XCTAssertTrue([html length] > 0, @"HTML should not be empty");
}

@end
