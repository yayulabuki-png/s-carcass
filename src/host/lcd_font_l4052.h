/* L4052B1J000 character-generator ROM reference.
 *
 * Transcribed from the manufacturer's 16x16 "Display Font List"
 * attached to the L4052B1J000 Delivery Specification, PDF page 11.
 *
 * The chart maps upper code bits horizontally and lower bits vertically.
 * The 192 ROM addresses are 0x20-0x7f and 0xa0-0xff. Each glyph is seven
 * rows, top to bottom, with bit 4 the leftmost dot. The remaining addresses
 * are blank in CGROM or are supplied by CGRAM (0x00-0x0f).
 *
 * The glyph payload uses one base-32 character per five-dot row.
 * Source: https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf
 */
#ifndef SCEMU_LCD_FONT_L4052_H
#define SCEMU_LCD_FONT_L4052_H

#include <array>
#include <cstddef>
#include <cstdint>

namespace scemu::host
{

static constexpr char L4052_FONT_DATA[] =
    "00000004444004AAA0000AAVAVAA4FKE5U4OP248J3CIK8LIDC4800002488842842224804LEL40044V440"
    "0000C48000V00000000CC01248G0EHJLPHE4C4444EEH1248VV2421HE26AIV22VGU11HE68GUHHEV124888"
    "EHHEHHEEHHF12C0CC0CC00CC0C48248G84200V0V008421248EH12404EH1DLLEEHHHVHHUHHUHHUEHGGGHE"
    "SIHHHISVGGUGGVVGGUGGGEHGNHHFHHHVHHHE44444E72222ICHIKOKIHGGGGGGVHRLLHHHHHPLJHHEHHHHHE"
    "UHHUGGGEHHHLIDUHHUKIHFGGE11UV444444HHHHHHEHHHHHA4HHHLLLAHHA4AHHHHHA444V1248GVE88888E"
    "HAV4V44E22222E4AH0000000000V842000000E1FHFGGMPHHU00EGGHE11DJHHF00EHVGE698S8880FHHF1E"
    "GGMPHHH40C444E20622ICGGIKOKIC44444E00QLLHH00MPHHH00EHHHE00UHUGG00DJF1100MPGGG00EGE1U"
    "88S889600HHHJD00HHHA400HHLLA00HA4AH00HHF1E00V248V244844244444448442448042V240048V840"
    "00000000000SKS7444000000444S0000G84000CC000V1V12400V16480024CK4004VH16000V44V002V6AI"
    "008V9A8000E22V00U2U2U000LL16000V000V156448124CK444VHH1240V4444V2V26AI28V9999I4V4V444"
    "0F9H12C8FI22240V1111VAVAA2480O1P12S0V124AH8V9A8870HH912C0F9L32C2S4V4480LLL124E0V4448"
    "888CA8844V448G0E0000V0V1A4AG4V24EL42222248042HHHHGGVGGGF0V1112C08K21104V44LL40V11A42"
    "0E0E0E1048GHV1011A4AG0V8V88788V9A880E2222V0V1V11VE0V1124IIII24804KKLLM0GGHIKO0VHHHHV"
    "0VHH1240O0112S4I80000SKS0000009LIIDA0E1FHF00EHUHU00EGCHE00HHHJT00FKIHE0069HHU00FHHHF"
    "00744K802Q200020622220K8K00004EKLE488S8S8FE0MPHHHA0EHHHE00MPHHU00DJHHF0EHVHHE000BLQ0"
    "00EHHARA0HHHJDVG848GV00VAAAJV0HA4AH00HHHHF01U4V4400V8F9H00VLVHH0040V040000000VVVVVVV";

static_assert(sizeof(L4052_FONT_DATA) - 1 == 192 * 7,
              "L4052 font table must contain 192 seven-row glyphs");

constexpr bool l4052_font_data_is_valid() noexcept
{
    for (std::size_t i = 0; i < sizeof(L4052_FONT_DATA) - 1; i++)
    {
        const char value = L4052_FONT_DATA[i];
        if (!((value >= '0' && value <= '9') || (value >= 'A' && value <= 'V')))
            return false;
    }
    return true;
}

static_assert(l4052_font_data_is_valid(),
              "L4052 font data must contain only five-bit base-32 row values");

constexpr uint8_t l4052_decode_row(char value) noexcept
{
    return value >= '0' && value <= '9'
        ? static_cast<uint8_t>(value - '0')
        : static_cast<uint8_t>(value - 'A' + 10);
}

constexpr std::array<std::array<uint8_t, 7>, 192> make_l4052_font() noexcept
{
    std::array<std::array<uint8_t, 7>, 192> result{};
    for (std::size_t glyph = 0; glyph < result.size(); glyph++)
        for (std::size_t row = 0; row < result[glyph].size(); row++)
            result[glyph][row] = l4052_decode_row(L4052_FONT_DATA[glyph * 7 + row]);
    return result;
}

inline constexpr auto L4052_GLYPHS = make_l4052_font();

constexpr std::size_t count_l4052_nonblank() noexcept
{
    std::size_t count = 0;
    for (const auto &glyph : L4052_GLYPHS)
    {
        bool visible = false;
        for (uint8_t row : glyph)
            visible = visible || row != 0;
        if (visible)
            ++count;
    }
    return count;
}

static_assert(count_l4052_nonblank() == 189,
              "L4052 ROM chart must have 189 visible 5x7 glyphs");

static_assert(L4052_GLYPHS[0x5a - 0x20] ==
              std::array<uint8_t, 7>{0x1f, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1f},
              "L4052 chart address 0x5A must decode as 'Z'");
static_assert(L4052_GLYPHS[0x61 - 0x20] ==
              std::array<uint8_t, 7>{0x00, 0x00, 0x0e, 0x01, 0x0f, 0x11, 0x0f},
              "L4052 chart address 0x61 must decode as 'a'");

static_assert(L4052_GLYPHS[0x41 - 0x20] ==
              std::array<uint8_t, 7>{0x0e, 0x11, 0x11, 0x11, 0x1f, 0x11, 0x11},
              "L4052 chart address 0x41 must decode as 'A'");
static_assert(L4052_GLYPHS[0x30 - 0x20] ==
              std::array<uint8_t, 7>{0x0e, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0e},
              "L4052 chart address 0x30 must decode as '0'");
static_assert(L4052_GLYPHS[0x20 - 0x20] == std::array<uint8_t, 7>{},
              "L4052 space entry must be blank");
static_assert(L4052_GLYPHS[96 + 0xa0 - 0xa0] == std::array<uint8_t, 7>{},
              "L4052 address 0xA0 must be blank");
static_assert(L4052_GLYPHS[96 + 0xfe - 0xa0] == std::array<uint8_t, 7>{},
              "L4052 address 0xFE must be blank");
static_assert(L4052_GLYPHS[96 + 0xff - 0xa0] ==
              std::array<uint8_t, 7>{0x1f, 0x1f, 0x1f, 0x1f, 0x1f, 0x1f, 0x1f},
              "L4052 address 0xFF must be a full-cell block");

inline const uint8_t *lcd_font_l4052_glyph(uint8_t code) noexcept
{
    static constexpr std::array<uint8_t, 7> blank{};
    if (code >= 0x20 && code < 0x80)
        return L4052_GLYPHS[code - 0x20].data();
    if (code >= 0xa0)
        return L4052_GLYPHS[96 + code - 0xa0].data();
    return blank.data();
}

inline uint8_t lcd_font_l4052_eighth_row(uint8_t code) noexcept
{
    return code == 0xff ? 0x1f : 0;
}

} // namespace scemu::host

#endif
