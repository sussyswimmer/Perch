import AppKit

// The engine's contract: lines and the answers they must give, as data. "Perch --calc-check" works
// each one out in US English with fixed exchange rates and prints what differs. "--all" adds the rows
// of later phases, "--verbose" prints every row. It also times a sheet of 300 lines. "Perch --calc
// '$100 in EUR'" prints one answer.

enum TallyCheck {
    /// The phase built so far. Rows of later phases are skipped unless --all is given.
    static let phase = 6

    enum Expect {
        case answer(String)
        /// Starts with this. Rows that depend on a rate check the currency only.
        case prefix(String)
        /// Any answer at all: a random number, today's date.
        case some
        case none
    }

    struct Row {
        let input: String
        let expect: Expect
    }

    struct Group {
        let name: String
        let phase: Int
        let rows: [Row]
        /// Asked one line at a time, as the Launcher asks.
        var launcher = false

        /// Rows written "input | answer". An empty answer means none, "*" any, "~€" one that starts with €.
        init(_ name: String, phase: Int, launcher: Bool = false, _ table: String) {
            self.name = name
            self.phase = phase
            self.launcher = launcher
            rows = table.split(separator: "\n").compactMap { line in
                // A row with no answer ends at its bar.
                let parts = line.hasSuffix(" |") ? [String(line.dropLast(2)), ""] : line.components(separatedBy: " | ")
                guard parts.count == 2 else { return nil }
                let input = parts[0].trimmingCharacters(in: .whitespaces)
                let expected = parts[1].trimmingCharacters(in: .whitespaces)
                if expected.isEmpty { return Row(input: input, expect: .none) }
                if expected == "*" { return Row(input: input, expect: .some) }
                if expected.hasPrefix("~") { return Row(input: input, expect: .prefix(String(expected.dropFirst()))) }
                return Row(input: input, expect: .answer(expected))
            }
        }
    }

    /// Units per US dollar, fixed so the answers do not move with the market.
    static let rates: [String: Double] = ["USD": 1, "EUR": 0.92, "GBP": 0.79, "JPY": 150, "VND": 25_400, "AUD": 1.52, "CAD": 1.37]

    static let groups: [Group] = [
        Group("Operators", phase: 1, """
        30 + 20 | 50
        30 plus 20 | 50
        3,000 - 12 | 2,988
        3,000 minus 12 | 2,988
        3 × 4 | 12
        3 * 4 | 12
        3 x 4 | 12
        3 times 4 | 12
        3 multiplied by 4 | 12
        1,000 / 200 | 5
        1,000 ÷ 200 | 5
        1,000 divided by 200 | 5
        3 ^ 2 | 9
        3 ** 2 | 9
        3 to the power of 2 | 9
        21 mod 5 | 1
        remainder of 21 divided by 5 | 1
        """),
        Group("Percentages, fractions, multipliers", phase: 1, """
        200 + 10% | 220
        10% on 200 | 220
        200 - 10% | 180
        10% off 200 | 180
        10% of 200 | 20
        25% × 200 | 50
        50 as a % of $300 | 16.67%
        30 as a % of 200 | 15%
        220 as a % on 200 | 10%
        30 as a % off 200 | 85%
        20 is 10% of what | 200
        180 is 10% off what | 200
        220 is 10% on what | 200
        10% on what is $200 | $181.82
        10% off what is $200 | $222.22
        50 to 75 is what % | 50%
        40 to 90 as % | 125%
        180 is what % off 200 | 10%
        180 is what % on 150 | 20%
        20 is what % of 200 | 10%
        if 20 is 30%, what is 60% | 40
        100% + 45% | 145%
        2/3 of 600 | 400
        50 as x of 5 | 10x
        20 to 40 as x | 2x
        50 to 75 is what x | 1.5x
        50% as fraction | 1/2
        20% as dec | 0.2
        $100 as number | 100
        """),
        // 240 km in miles is 149.13 mi here, not 149 mi: one rule of two decimal places, the same
        // that gives 45.36 kg for 100 pounds.
        Group("Units, conversions, rates", phase: 1, """
        10 km in m | 10,000 m
        days in 3 weeks | 21 days
        100 pounds in kg | 45.36 kg
        10m × 10m | 100 m²
        5 hours 30 minutes to seconds | 19,800 s
        meters in 10 km | 10,000 m
        km m | 1 km = 1,000 m
        5 km cast miles | 5 mi
        3 operations/second × 5 minutes | 900 operations
        $30 × 4 days | $120.00
        300 + 20 km | 320 km
        1km + 1,000m | 2 km
        1 cm in px at 326 ppi | 128.35 px
        90 degrees in hours | 6h 0m 0s
        240 km in miles | 149.13 mi
        """),
        Group("Currencies", phase: 1, """
        $200 + €200 | ~€
        $100 in EUR | ~€
        $100 in EUR | €92.00
        €50 in USD | $54.35
        100 GBP in JPY | ¥18,987
        5,000 yen in dollars | $33.33
        USD 100 + 10% | $110.00
        """),
        Group("More arithmetic and units", phase: 1, """
        10 km / 2 h | 5 km/h
        $60/day x 5 days | $300.00
        hotel 4 nights x $180 | $720.00
        5 ft 3 in to cm | 160.02 cm
        1 GiB in MiB | 1,024 MiB
        2 hours 30 min in h | 2.5 h
        100 °F in °C | 37.78 °C
        1.5M + 500k | 2M
        1e3 + 1 | 1,001
        2(3 + 4) | 14
        21 % 5 | 1
        0.5 as % | 50%
        1/3 | 0.33
        1 / 0 |
        """),
        Group("Launcher", phase: 1, launcher: true, """
        lunch was $55 + 25% tip | $68.75
        $1,200 + 15% tax | $1,380.00
        15% of 230 | 34.5
        5 km to mi | 3.11 mi
        2+2 | 4
        (3+4)*2 | 14
        2^10 | 1,024
        10/4 | 2.5
        1,000 x 3 | 3,000
        -5+3 | -2
        30 c to f | 86 °F
        300 k to c | 26.85 °C
        50 kmh to mph | 31.07 mph
        1 gb to mb | 1,000 MB
        2 h to min | 120 min
        45 usd to vnd | ₫1,143,000
        usd to vnd | $1.00 = ₫25,400
        km m | 1 km = 1,000 m
        safari |
        iphone 15 |
        5 km |
        $100 |
        1password |
        I won 5 games |
        time in tokyo |
        5pm london in sf |
        17:30 tokyo to nyc |
        in 10 days |
        3 weeks from now |
        days until dec 25 |
        monday in 3 weeks |
        top 10 of 2024 |
        windows 11 |
        define 3d |
        """),
        Group("Variables", phase: 3, """
        discount = 10% | 10%
        monthly rent = $1,900 // 2018 | $1,900.00
        monthly rent = $2,150 // 2019 | $2,150.00
        monthly rent / 4 people | $537.50
        """),
        Group("Comments and formatting", phase: 3, """
        # This is a heading |
        --- |
        Cost of iPhone: $999 | $999.00
        // 1 + 2 |
        $128 + $45 // on 10-02-2019 | $173.00
        $999 (for iPhone 16) | $999.00
        Boeing "747" is $386.8M | $386.8M
        """),
        Group("More variables", phase: 3, """
        price = $12 | $12.00
        tax rate = 8% | 8%
        price + tax rate | $12.96
        price x 3 | $36.00
        items = 4 | 4
        items += 2 | 6
        items x price | $72.00
        my_rent = $500 | $500.00
        my rent / 2 | $250.00
        --- |
        price |
        """),
        Group("Subtotals and totals", phase: 3, """
        subtotal |
        # Trip |
        Flights: $1,240 | $1,240.00
        hotel 4 nights x $180 | $720.00
        subtotal | $1,960.00
        + 8% tax | $2,116.80
        food $60 x 5 | $300.00
        total | $2,416.80
        # A subtotal stops at a heading |
        $100 | $100.00
        # Heading |
        $20 | $20.00
        $30 | $30.00
        subtotal | $50.00
        $5 | $5.00
        --- |
        $7 | $7.00
        subtotal | $7.00
        $10 | $10.00
        - $4 | $6.00
        snacks = subtotal | $6.00
        snacks x 2 | $12.00
        Food: total | $25.00
        Subtotal: |
        - eggs 12 | 12
        - milk 3 | 3
        * bread 2 | 2
        20 + 5 | 25
        - 5 | 20
        -5 | *
        $100 | $100.00
        / $50 | 2
        # A count among money is left out |
        nights = 3 | 3
        $10 x nights | $30.00
        subtotal | $30.00
        # A name used below is not added up |
        rate = $50 | $50.00
        crew = 8 | 8
        subtotal |
        rate x crew | $400.00
        fee = $25 | $25.00
        subtotal | $425.00
        # Mixed kinds add up the kind most share |
        $12 lunch | $12.00
        5 km walk | 5 km
        $8 coffee | $8.00
        subtotal | $20.00
        per person = 3 | 3
        $120 per 4 | $30.00
        """),
        Group("Launcher, sheet lines", phase: 3, launcher: true, """
        rent = $5 + $3 |
        subtotal |
        total |
        5 + 5 = 10 | 10
        """),
        Group("Tags", phase: 6, """
        $20 lunch #food | $20.00
        $30 dinner #food | $30.00
        total of #food | $50.00
        average of #food | $25.00
        """),
        Group("Functions", phase: 6, """
        larger of 100 and 200 | 200
        smaller of 5 and 10 | 5
        half of 175 | 87.5
        midpoint between 150 and 300 | 225
        random number between 1 and 10 | *
        gcd of 20 and 30 | 10
        lcm of 5 and 8 | 40
        10 permutation 3 | 720
        25 combination 3 | 2,300
        clamp 26 between 5 and 25 | 25
        6 is to 60 as 8 is to what | 80
        """),
        Group("Dates and time", phase: 6, """
        June 20 + 3 weeks | 11 July
        3 weeks from today | *
        20 June + 3 weeks | 11 July
        June 20th + 10 days | 30 June
        3 days after June 20 | 23 June
        2 weeks before June 20 | 6 June
        2030-01-31 + 1 month | 28 February 2030
        June 20, 2030 - 1 year | 20 June 2029
        days between June 1 and June 20 | 19 days
        weeks between June 1 and June 29 | 4 weeks
        June 20 - June 1 | 19 days
        June 1 to June 20 | 19 days
        workdays between June 1 and June 13 | 10 days
        today + 1 day | *
        2 weeks ago | *
        days until tomorrow | 1 day
        9:30am + 2h 45m | 12:15 PM
        14:45 - 30 min | 2:15 PM
        3pm + 90 minutes | 4:30 PM
        5pm - 9:30am | 7.5 h
        noon + 1 hour | 1:00 PM
        2030-06-20 as iso | 2030-06-20
        86400 as date | *
        June 20 x 2 |
        maybe 5 | 5
        I may need 3 more | 3
        """),
        Group("Words with hyphens", phase: 6, """
        T-shirt $20 | $20.00
        Wi-Fi $10 | $10.00
        $30 check-in fee | $30.00
        x-ray $200 | $200.00
        COVID-19 test $40 | $40.00
        F-150 $30,000 | $30,000.00
        and/or $5 | $5.00
        3-night stay x $180 | $540.00
        10-pack batteries $12 | $12.00
        2 T-shirts x $20 | $40.00
        5km-3km | 2 km
        $50-$20 | $30.00
        4 people-1 | 3
        rent = $1,000 | $1,000.00
        tax = 8% | 8%
        rent-tax | $920.00
        rent-5 | $995.00
        tax-free $50 | $50.00
        # Names with a digit or an apostrophe |
        q1 = $500 | $500.00
        q2 = $700 | $700.00
        mom's = $40 | $40.00
        q2-q1 | $200.00
        $1,000-q1 | $500.00
        q2-mom's | $660.00
        # A minus after the unit of a rate, and before a currency with letters |
        $120/month-10% | $108.00/month
        100 km/h-20 km/h | 80 km/h
        US$50-US$20 | $30.00
        USD 50-USD 20 | $30.00
        # Numbers inside a word |
        7-in-1 hub $40 | $40.00
        9-to-5 job $4,000 | $4,000.00
        2 3-day passes x $45 | $90.00
        2 12-packs x $8 | $16.00
        2 x 3-day pass $45 | $90.00
        $45 x 3-day pass | $135.00
        27-in to cm | 68.58 cm
        $300 27-in monitor | $300.00
        $45 for a 3-day pass | $45.00
        $999 MacBook 14-inch | $999.00
        $8 for a 12-pack + $2 | $10.00
        2 x 27-in monitor $300 | $600.00
        2 x 3-day pass 45 USD | $90.00
        # The size counts when the price is for each of its unit |
        2 x 8-hour shifts x $25/hour | $400.00
        2 8-hour shifts x $25/hour | $400.00
        5 8-hour days x $30/hour | $1,200.00
        3x 8-hour shift x $25/hour | $600.00
        2 5-kg bags x $12/kg | $120.00
        # A dash before the price |
        T-shirt - $20 | $20.00
        5-star hotel - $200 | $200.00
        7-in-1 hub - $40 | $40.00
        Refund - $20 | -$20.00
        T-shirt - 20 EUR | €20.00
        Wi-Fi - 40 | 40
        T-shirt - 2 x $20 | $40.00
        Wi-Fi bill: refund - $20 | -$20.00
        8-hour shift - 30 min | 7.5 h
        $45 + 3-day pass $10 | $55.00
        $50 + 2 x 3-day pass $45 | $140.00
        12-pack - 3 | 9
        # All of a word goes, not its first half |
        $12 gift for 7-year-old son | $12.00
        $40 for 2-year-old's toys | $40.00
        $20 for a 2-for-1 deal | $20.00
        $12 at 7-Eleven + $5 | $17.00
        45 € 3-day ticket | €45.00
        # What a pack holds is no part of the price, how long a stay lasts is |
        2 x 12-pack soda x $6 | $12.00
        3 x 6-pack beer x $9 + $2 | $29.00
        2 x 3-night stay x $180 | $1,080.00
        $200 deposit, 3-night stay x $180 | $540.00
        """),
        Group("Rates and counts", phase: 6, """
        40 hours x $25/hour | $1,000.00
        40 hours x $25 per hour | $1,000.00
        $25/hour x 40 hours | $1,000.00
        5 days x $60/day | $300.00
        2 people x $50/day x 5 days | $500.00
        3 x $25/hour | $75.00/h
        300 km x 6 L/100km | 18 L
        100 km / 50 km/h | 2 h
        4 nights x $180 / 2 people | $360.00
        40 hours x $25/hour-20% | $800.00
        $25/hour x 40 hours/week | $1,000.00/week
        3 nights x $120/night | $360.00
        4 nights at Hilton x $180/night | $720.00
        3 people x $25 per person | $75.00
        3 nights x 120 USD/night | $360.00
        $120/night for 3 nights | $120.00
        $25 per hour-20% | $20.00/h
        $50/night-20% | $40.00
        guests = 4 | 4
        $600 / the guests | $150.00
        $100 / people (4) | $25.00
        $25/person (4) | $100.00
        $30/class (8) | $240.00
        1200 € / Personen (2) | €600.00
        $25/person, $100 total | $100.00
        Apt 4/B $1,200 | $1,200.00
        120 €/night for 3 nights | €120.00
        100 USD/night for 3 nights | $100.00
        $20 per COVID-19 test | $20.00
        $30 per B-12 shot | $30.00
        # A rate leaves the hours beside it an answer |
        8.5 h + 7 h at $20/h | 15.5 h
        12 ft x 15 ft tiles at $4/sq ft | 180 ft²
        # A count written on its x |
        3x $25 | $75.00
        3x $25 shirts | $75.00
        3x eggs $2 | $6.00
        2x $5 + 3x $4 | $22.00
        $25 x3 | $75.00
        $25 shirt x3 | $75.00
        4 nights x3 | 12
        3x iPhone 15 $999 | $999.00
        $60,000 BMW X5 | $60,000.00
        2 x4 lumber $5 | $5.00
        2x 500g pasta $3 | $3.00
        1x 1TB SSD $80 | $80.00
        10x zoom lens $300 | $300.00
        2x digital scale x $25 | $50.00
        2x 500g pasta 3 dollars | $3.00
        $45 in SF | $45.00
        # A price is not lost to the size beside it |
        8x10 rug $200 | $200.00
        3/$10 deal | $10.00
        w/ tax $50 | $50.00
        $100 USD in EUR | €92.00
        $450 USD + $35 | $485.00
        rent $1,500 CAD | CA$1,500.00
        $240 / party size 8 | $30.00
        $240 / party members (6) | $40.00
        Trade-in - $8,000 | -$8,000.00
        3-day discount - $50 | -$50.00
        2 45-lb plates in kg | 40.82 kg
        AC/DC adapter $15 | $15.00
        Tesla Model X - $80,000 | $80,000.00
        9am-5pm x $20 | $20.00
        Zimmer 3/A 850 € | €850.00
        size 8-10 dress $30 | $30.00
        W32/L34 jeans $50 | $50.00
        $45,000 2022 bmw x3 | $45,000.00
        $999 iPhone X + $50 case | $1,049.00
        $999 iPhone X - $50 | $949.00
        iPhone X $999 | $999.00
        iPhone X $999 + $50 | $1,049.00
        Tesla Model X $80,000 - $7,500 | $72,500.00
        tickets x $45 + $10 | $55.00
        $100 / $20 | 5
        $60/200 as % | 30%
        beer $6 (x2) + $3 | $9.00
        # A sum goes on across a place |
        4 nights at Hilton x $180 | $720.00
        4 nights at the Hilton in Paris x $180 | $720.00
        3 tickets to Hanoi x $50 | $150.00
        3 bags of rice x $20 | $60.00
        $180 at Hilton + $50 | $230.00
        5 °C to -3 °C | -3 °C
        5 in pipe / 2 | 2.5 in
        10% off lunch $20 | $18.00
        $1,200 flat in Berlin x 12 | $14,400.00
        # What follows the mark is no amount |
        $50 at Nike - shoes | $50.00
        $40 on food + drinks | $40.00
        $60 on dinner per person | $60.00
        5 km to work - bike | 5 km
        """),
        Group("Launcher, hyphens and counts", phase: 6, launcher: true, """
        3x $25 | $75.00
        40 hours x $25/hour | $1,000.00
        wi-fi |
        t-shirt $20 |
        windows 11 x64 |
        Windows 11 X64 |
        windows 10 x32 |
        2x iphone 15 |
        2024 bmw x5 |
        7-in-1 hub |
        9-to-5 mac |
        1-800-CONTACTS |
        2x 32gb ram |
        2x 3 kg | 6 kg
        2x 500g flour to lb | 2.2 lb
        3x 20 min intervals in hours | 1 h
        covid-19 |
        """),
        Group("More tags and functions", phase: 6, """
        $12 coffee #food #treat | $12.00
        $8 bus #travel | $8.00
        $30 dinner #food | $30.00
        sum of #food | $42.00
        count of #food | 2
        median of #food | $21.00
        total of #treat | $12.00
        total of #nothing |
        total | $50.00
        larger of 5 km and 3000 m | 5 km
        smaller of $5 and $3 | $3.00
        half of $90 | $45.00
        maximum of 3 and 9 | 9
        midpoint of 10 and 20 | 15
        gcd of 12 and 18 | 6
        lcm of 4 and 6 | 12
        5 choose 2 | 10
        clamp 3 between 5 and 25 | 5
        clamp 12 between 5 and 25 | 12
        2 is to 4 as $10 is to what | $20.00
        rent and bills $900 | $900.00
        half the cake 2 | 2
        """),
    ]

    private static func matches(_ expect: Expect, _ got: String?) -> Bool {
        switch expect {
        case .answer(let text): return got == text
        case .prefix(let text): return got?.hasPrefix(text) == true
        case .some: return got != nil
        case .none: return got == nil
        }
    }

    private static func describe(_ expect: Expect) -> String {
        switch expect {
        case .answer(let text): return text
        case .prefix(let text): return "one starting " + text
        case .some: return "an answer"
        case .none: return "no answer"
        }
    }

    /// The figure at the foot of a sheet in each of its four modes. Subtotals add nothing of their
    /// own, a line that goes on from the one above adds only its change, and a length among the
    /// money is left out of the money.
    private static func footChecks(_ engine: TallyEngine) -> [(name: String, ok: Bool)] {
        let sheet = ["$10", "$20", "subtotal", "+ $30", "5 km", "discount = 10%", "$40"]
        let results = engine.evaluate(sheet.map { LineInput(id: UUID(), text: $0, references: []) }, definitions: .none)
        func shown(_ mode: TallyTotalMode) -> String { engine.summary(results, mode: mode)?.answer ?? "nothing" }
        // Money in two currencies adds up only with rates: without them a euro would count as a dollar.
        func lines(_ texts: [String]) -> [LineInput] { texts.map { LineInput(id: UUID(), text: $0, references: []) } }
        let bare = TallyEngine(rates: [:], locale: Locale(identifier: "en_US"))
        let mixed = ["$1,240", "€45", "subtotal"]
        let known = engine.evaluate(lines(mixed), definitions: .none)
        let unknown = bare.evaluate(lines(mixed), definitions: .none)
        let euros = bare.evaluate(lines(["€10", "€5"]), definitions: .none)
        // The ratio of two prices is a plain number, so two of them add up whatever their currencies were.
        let ratios = bare.evaluate(lines(["$240 / $60", "€90 / €30"]), definitions: .none)
        let both = engine.summary(known, mode: .sum)?.answer
        let now = Date()
        return [
            ("the total adds the money and leaves out the length: " + shown(.sum), shown(.sum) == "$100.00"),
            ("the average: " + shown(.average), shown(.average) == "$25.00"),
            ("the count takes every line that counts: " + shown(.count), shown(.count) == "5"),
            ("the median: " + shown(.median), shown(.median) == "$25.00"),
            ("an empty sheet has no total", engine.summary([], mode: .sum) == nil),
            ("two currencies add up with rates: " + String(describing: both), both == "€1,185.80" && known[2].answer == "€1,185.80"),
            ("two currencies have no total without rates", bare.summary(unknown, mode: .sum) == nil && bare.summary(unknown, mode: .average) == nil
                && bare.summary(unknown, mode: .median) == nil && unknown[2].answer == nil),
            ("they are still counted without rates", bare.summary(unknown, mode: .count)?.answer == "2"),
            ("one currency adds up without rates: " + String(describing: bare.summary(euros, mode: .sum)?.answer), bare.summary(euros, mode: .sum)?.answer == "€15.00"),
            ("ratios of prices add up without rates: " + String(describing: bare.summary(ratios, mode: .sum)?.answer), bare.summary(ratios, mode: .sum)?.answer == "7"),
            ("rates are not asked for twice within a minute", !CurrencyRates.due(now: now, asked: now.addingTimeInterval(-30), fetched: .distantPast, empty: true)),
            ("a clock set back does not hold the asking off", CurrencyRates.due(now: now, asked: now.addingTimeInterval(86_400), fetched: .distantPast, empty: true)),
            ("rates in hand are kept twelve hours", !CurrencyRates.due(now: now, asked: .distantPast, fetched: now.addingTimeInterval(-3_600), empty: false)
                && CurrencyRates.due(now: now, asked: .distantPast, fetched: now.addingTimeInterval(-46_800), empty: false)),
            ("a share of two currencies waits for their rates", TallyEngine(rates: [:], locale: Locale(identifier: "en_US"))
                .evaluate([LineInput(id: UUID(), text: "€5 as % of $20", references: [])], definitions: .none)[0].waitsForRates),
            ("with no rates Perch asks", CurrencyRates.due(now: now, asked: .distantPast, fetched: now, empty: true)),
        ]
    }

    /// References: a line that uses the answer of a line above by its id, so lines put in above
    /// the line it points at change nothing, and a change to that line shows at once.
    @MainActor
    private static func referenceChecks(_ engine: TallyEngine) -> [(name: String, ok: Bool)] {
        var out: [(String, Bool)] = []
        func answers(_ lines: [TallyLine]) -> [String?] {
            engine.evaluate(lines.map { line in
                let split = TallyRefs.split(line.text)
                return LineInput(id: line.id, text: split.text, references: split.refs)
            }, definitions: .none).map(\.answer)
        }
        let first = TallySheet(text: "Flights: $1,240\n4 nights x $180").lines
        let ref = TallyRefs.stored(first[1].id)
        let using = ref + " + " + TallyRefs.stored(first[0].id)
        var lines = TallySheet.lines(for: "Flights: $1,240\n4 nights x $180\n" + using, keeping: first)
        out.append(("a reference shows the answer of its line", answers(lines).last == "$1,960.00"))

        // Five lines with answers of their own go in above the line the reference points at.
        let five = "1\n2\n3\n4\n5\n"
        lines = TallySheet.lines(for: "Flights: $1,240\n" + five + "4 nights x $180\n" + using, keeping: lines)
        let moved = answers(lines)
        out.append(("five lines put in above a referenced line: the reference still shows " + (moved.last.flatMap { $0 } ?? "nothing"),
                    lines.count == 8 && lines[6].id == first[1].id && moved.last == "$1,960.00"))
        lines = TallySheet.lines(for: five + "Flights: $1,240\n" + five + "4 nights x $180\n" + using, keeping: lines)
        out.append(("five more at the top change nothing", answers(lines).last == "$1,960.00"))
        lines = TallySheet.lines(for: five + "Flights: $1,240\n" + five + "5 nights x $180\n" + using, keeping: lines)
        out.append(("a change to the referenced line shows at once", answers(lines).last == "$2,140.00"))
        lines = TallySheet.lines(for: five + "Flights: $1,240\n" + five + using, keeping: lines)
        out.append(("a reference to a line that is gone has no answer", answers(lines).last == .some(nil)))

        // Words put in front of a line, and then a return after them.
        let hotel = TallySheet(text: "$20").lines
        let used = "\n" + TallyRefs.stored(hotel[0].id) + " x 2"
        var memory = TallyMemory()
        var sheet = TallySheet.lines(for: "$20" + used, keeping: hotel)
        for text in ["$5$20" + used, "$5\n$20" + used] {
            let next = TallySheet.lines(for: text, keeping: sheet, memory: memory)
            memory.note(from: sheet, to: next, text: text)
            sheet = next
        }
        out.append(("a line put in front of a referenced line leaves the reference alone", answers(sheet) == ["$5.00", "$20.00", "$40.00"]))

        let below = TallySheet(text: "2 x 3\n10").lines
        let up = TallySheet.lines(for: TallyRefs.stored(below[1].id) + " + 1\n10", keeping: below)
        out.append(("a reference to a line below has no answer", answers(up).first == .some(nil)))
        let km = TallySheet(text: "5 km").lines
        let metres = TallySheet.lines(for: "5 km\n" + TallyRefs.stored(km[0].id) + " in m", keeping: km)
        out.append(("a reference keeps its units", answers(metres).last == "5,000 m"))
        let cont = TallySheet.lines(for: "5 km\n" + TallyRefs.stored(km[0].id) + "\n+ 2 km", keeping: km)
        out.append(("the next line goes on from a line that is only a reference", answers(cont).last == "7 km"))
        let named = TallySheet.lines(for: "5 km\nrun = " + TallyRefs.stored(km[0].id) + " x 2\nrun", keeping: km)
        out.append(("a name can hold a reference", answers(named).last == "10 km"))

        let split = TallyRefs.split("a " + ref + " b " + ref + " {ref:nope} {ref:")
        out.append(("stored references read back as marks, and anything else stays text",
                    split.refs == [first[1].id, first[1].id] && split.text == "a " + TallyRefs.mark + " b " + TallyRefs.mark + " {ref:nope} {ref:"))
        let typed = TallyRefs.attributed(using + " x 2", attributes: [:]) { id in
            NSAttributedString(attachment: TallyReferenceAttachment(line: id, shown: id == first[1].id ? "$720.00" : "$1,240.00"))
        }
        out.append(("the editor's text is stored with the ids", TallyRefs.stored(typed) == using + " x 2"))
        out.append(("other apps get the answers", TallyRefs.shown(typed) == "$720.00 + $1,240.00 x 2"))
        let big = engine.evaluate([LineInput(id: UUID(), text: "VND 25,400 x 45", references: [])], definitions: .none)[0]
        let literal = big.amount.flatMap { engine.literal($0) } ?? ""
        let again = engine.evaluate([LineInput(id: UUID(), text: literal, references: [])], definitions: .none)[0].answer
        out.append(("unlink writes the whole figure, which reads back as the same answer: " + literal, literal == "₫1,143,000" && again == big.answer))
        out.append(("a sheet's name leaves out references", TallySheet(text: ref + " Trip").title == "Trip"))

        // A line a reference uses is an input, as a line that gives a name its amount is.
        let flights = TallySheet(text: "$1,240").lines
        let half = TallySheet.lines(for: "$1,240\n" + TallyRefs.stored(flights[0].id) + " / 2", keeping: flights)
        let halfSum = engine.summary(engine.evaluate(half.map { line in
            let split = TallyRefs.split(line.text)
            return LineInput(id: line.id, text: split.text, references: split.refs)
        }, definitions: .none), mode: .sum)?.answer
        out.append(("the total takes the line that uses a reference, not the line it uses: " + (halfSum ?? "nothing"), halfSum == "$620.00"))
        let block = TallySheet(text: "$10\n$20\nsubtotal").lines
        let both = TallySheet.lines(for: "$10\n$20\nsubtotal\n" + TallyRefs.stored(block[2].id) + " + " + TallyRefs.stored(block[1].id), keeping: block)
        out.append(("a subtotal that loses an input shows its new amount to the reference", answers(both) == ["$10.00", "$20.00", "$10.00", "$30.00"]))
        let noted = TallySheet.lines(for: "$1,240\n$5 + $3 // was " + TallyRefs.stored(flights[0].id), keeping: flights)
        let notedSum = engine.summary(engine.evaluate(noted.map { line in
            let split = TallyRefs.split(line.text)
            return LineInput(id: line.id, text: split.text, references: split.refs)
        }, definitions: .none), mode: .sum)?.answer
        out.append(("a reference in a comment leaves its line in the total: " + (notedSum ?? "nothing"), notedSum == "$1,248.00"))
        let run = NSMutableAttributedString(string: "a" + TallyRefs.mark + "b")
        run.addAttribute(.attachment, value: TallyReferenceAttachment(line: first[0].id, shown: "$1,240.00"), range: NSRange(location: 0, length: 3))
        out.append(("only the mark itself is stored as the reference", TallyRefs.stored(run) == "a" + TallyRefs.stored(first[0].id) + "b"))
        let stray = TallyRefs.attributed("x " + TallyRefs.mark + " " + TallyRefs.stored(first[0].id), attributes: [:]) { _ in NSAttributedString(string: "R") }
        out.append(("a mark with no reference behind it does not take the reference's place", stray.string == "x  R"))
        return out.map { (name: $0.0, ok: $0.1) }
    }

    /// Scratchpad's hand-over, in a folder of its own: its pads become sheets, the old file is
    /// kept under another name and never deleted, and nothing is taken twice.
    @MainActor
    private static func scratchChecks() -> [(name: String, ok: Bool)] {
        var out: [(String, Bool)] = []
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("tally-scratch-" + UUID().uuidString, isDirectory: true)
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: folder) }
        let scratch = folder.appendingPathComponent("scratch.json")
        let first = UUID(), empty = UUID(), third = UUID()
        let when = Date(timeIntervalSinceReferenceDate: 800_000_000)
        func pad(_ id: UUID, _ text: String, _ edited: Int = 800_000_000) -> String {
            "{\"id\":\"" + id.uuidString + "\",\"text\":" + ((try? JSONEncoder().encode(text)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\"") + ",\"edited\":" + String(edited) + "}"
        }
        // The third pad was edited before the first: the sheets keep the pads' order all the same.
        let original = "[" + [pad(first, "Lunch $12\ncoffee 2 x $4"), pad(empty, "  \n"), pad(third, "notes\r\n5 km in miles", 700_000_000)].joined(separator: ",") + "]"
        try? Data(original.utf8).write(to: scratch)
        var sheets = [TallySheet(text: "# Already here")]
        var saved: [TallySheet] = []
        let result = TallyStore.adoptScratch(at: scratch, into: &sheets) { saved = $0; return true }
        let kept = folder.appendingPathComponent("scratch-migrated.json")
        out.append(("each pad with something on it becomes a sheet", result == .adopted(sheets: 2, kept: "scratch-migrated.json") && sheets.count == 3))
        out.append(("a sheet keeps its pad's id, text and date", sheets.count == 3 && sheets[1].id == first && sheets[1].text == "Lunch $12\ncoffee 2 x $4" && sheets[1].edited == when && sheets[2].edited == Date(timeIntervalSinceReferenceDate: 700_000_000)))
        out.append(("the compact window numbers the pads' sheets in the pads' order", TallyStore.oldestFirst(Array(sheets.dropFirst())).map(\.id) == [first, third]))
        out.append(("a pad's other line breaks become newlines", sheets.count == 3 && sheets[2].id == third && sheets[2].text == "notes\n5 km in miles"))
        out.append(("the sheets are saved before the file is renamed", saved.count == 3))
        let keptText = (try? Data(contentsOf: kept)).flatMap { String(data: $0, encoding: .utf8) }
        out.append(("the old file is kept as scratch-migrated.json, as it was", !manager.fileExists(atPath: scratch.path) && keptText == original))

        // The same pads again, as if scratch.json had been written once more: nothing twice.
        try? Data(original.utf8).write(to: scratch)
        sheets[1].lines = [TallyLine(text: "Lunch $15")]
        let again = TallyStore.adoptScratch(at: scratch, into: &sheets) { _ in true }
        out.append(("pads already taken in are not taken twice, even once their sheets change, and the first copy stays", again == .adopted(sheets: 0, kept: "scratch-migrated-2.json") && sheets.count == 3 && manager.fileExists(atPath: kept.path)))
        let edited = "[" + pad(first, "Lunch $12 and a tip", 800_000_100) + "]"
        try? Data(edited.utf8).write(to: scratch)
        let later = TallyStore.adoptScratch(at: scratch, into: &sheets) { _ in true }
        out.append(("a pad edited after it was taken in comes in again as a sheet of its own", later == .adopted(sheets: 1, kept: "scratch-migrated-3.json") && sheets.count == 4 && sheets[3].id != first && sheets[3].text == "Lunch $12 and a tip"))

        try? Data(original.utf8).write(to: scratch)
        var untouched = [TallySheet(text: "x")]
        let notSaved = TallyStore.adoptScratch(at: scratch, into: &untouched) { _ in false }
        out.append(("sheets that cannot be saved leave the file where it is", notSaved == .notSaved && untouched.count == 1 && manager.fileExists(atPath: scratch.path)))
        try? Data("not pads".utf8).write(to: scratch)
        let unreadable = TallyStore.adoptScratch(at: scratch, into: &untouched) { _ in true }
        out.append(("a file that cannot be read is left as it is", unreadable == .unreadable && (try? String(contentsOf: scratch, encoding: .utf8)) == "not pads"))
        try? manager.removeItem(at: scratch)
        out.append(("no file, nothing to do", TallyStore.adoptScratch(at: scratch, into: &untouched) { _ in true } == .none))
        let older = TallySheet(text: "a")
        var newer = TallySheet(text: "b")
        newer.created = older.created.addingTimeInterval(-60)
        out.append(("the compact window numbers sheets oldest first", TallyStore.oldestFirst([older, newer]).map(\.id) == [newer.id, older.id]))
        return out.map { (name: $0.0, ok: $0.1) }
    }

    /// The store of sheets: ids that stay with their lines, a file that reads back as it was
    /// written, and an unreadable file put aside rather than written over. It works in a folder of
    /// its own, never in Perch's.
    @MainActor
    private static func storeChecks() -> [(name: String, ok: Bool)] {
        var out: [(String, Bool)] = []
        let old = TallySheet(text: "a\nb\nc").lines
        let typed = TallySheet.lines(for: "a\nbx\nc", keeping: old)
        out.append(("typing in a line keeps every id", typed.map(\.id) == old.map(\.id)))
        let above = TallySheet.lines(for: "new\nnew 2\na\nb\nc", keeping: old)
        out.append(("lines added above keep the ids below", Array(above.suffix(3)).map(\.id) == old.map(\.id)))
        let split = TallySheet.lines(for: "a\nb1\nb2\nc", keeping: old)
        out.append(("a split line keeps its id on its first half", split.map(\.id)[0...1] == old.map(\.id)[0...1] && split[3].id == old[2].id && split[2].id != old[1].id))
        let removed = TallySheet.lines(for: "a\nc", keeping: old)
        out.append(("a removed line leaves the others their ids", removed.map(\.id) == [old[0].id, old[2].id]))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tally-check-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("sheets.json")
        var sheet = TallySheet(text: "# Trip\nFlights: $1,240\nhotel 4 nights x $180")
        sheet.lines[1].decimals = 0
        sheet.pinned = true
        sheet.totalMode = .median
        let wrote = TallyStore.write([sheet], to: url)
        out.append(("a sheet reads back as it was written", wrote && TallyStore.read(url).sheets == [sheet]))
        let mode = (try? FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue
        out.append(("the file is readable by this user only", mode == 0o600))
        try? Data("not a sheet".utf8).write(to: url)
        let none = TallyStore.read(url).sheets
        let kept = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix("sheets-unreadable-") }
        let keptText = kept.first.flatMap { try? String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8) }
        out.append(("an unreadable file is put aside, not written over", none.isEmpty && !FileManager.default.fileExists(atPath: url.path) && keptText == "not a sheet"))
        let id = UUID().uuidString
        try? Data(("[{\"id\":\"" + id + "\",\"lines\":[{\"id\":\"" + UUID().uuidString + "\",\"text\":\"2 + 2\"}]}]").utf8).write(to: url)
        let older = TallyStore.read(url).sheets
        out.append(("a file with fewer fields still opens", older.count == 1 && older[0].text == "2 + 2" && older[0].notation && older[0].id.uuidString == id))
        // One sheet that cannot be read: the others open, and the file is copied aside first.
        let good = UUID().uuidString
        try? Data(("[{\"id\":\"" + good + "\",\"lines\":[{\"text\":\"1 + 1\"}]},{\"id\":7,\"lines\":\"oops\"}]").utf8).write(to: url)
        let mixed = TallyStore.read(url)
        let copies = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix("sheets-unreadable-") }.count
        out.append(("a sheet that cannot be read leaves the others, and the file is copied aside", mixed.safe && mixed.sheets.count == 1 && mixed.sheets[0].text == "1 + 1" && copies >= 1))
        out.append(("a sheet is named by its first line", sheet.title == "Trip" && TallySheet(text: "\n  \n").title == "New Sheet"))
        return out.map { (name: $0.0, ok: $0.1) }
    }

    /// The definition sheet's names and units in other sheets and the Launcher, decimal places for
    /// one line, what a name shows under the pointer, and the clock of another place.
    @MainActor
    static func definitionChecks(_ engine: TallyEngine, _ launcher: TallyEngine) -> [(name: String, ok: Bool)] {
        func lines(_ texts: [String]) -> [LineInput] { texts.map { LineInput(id: UUID(), text: $0, references: []) } }
        var out: [(String, Bool)] = []
        let source = lines(["# Definitions", "rate = $50", "1 sprint = 2 weeks", "a dozen = 12", "release = 3 sprints", "tax = 8%"])
        let found = engine.definitions(from: source)
        let own = engine.evaluate(source, definitions: engine.unitDefinitions(from: source)).map(\.answer)
        out.append(("the definition sheet reads its own units", own == [nil, "$50.00", "2 weeks", "12", "3 sprints", "8%"]))
        let sheet = ["rate x 8", "3 sprints in days", "2 dozen + 6", "2 dozen x $3", "release in days", "$200 + tax", "rate = $10", "rate x 2", "---", "rate x 2"]
        let answers = engine.evaluate(lines(sheet), definitions: found).map(\.answer)
        out.append(("a global name works in another sheet", answers[0] == "$400.00" && answers[5] == "$216.00"))
        out.append(("a unit made in the definition sheet converts", answers[1] == "42 days" && answers[4] == "42 days"))
        out.append(("a number made in the definition sheet multiplies", answers[2] == "30" && answers[3] == "$72.00"))
        out.append(("a name given in the sheet wins over the global one", answers[7] == "$20.00"))
        out.append(("a divider brings the global name back", answers[9] == "$100.00"))
        let plain = engine.evaluate(lines(["rate x 8", "3 sprints in days"]), definitions: .none).map(\.answer)
        out.append(("without a definition sheet the words mean nothing: " + String(describing: plain), plain[0] == nil && plain[1] != "42 days"))
        var global = launcher
        global.definitions = found
        out.append(("the Launcher knows the global names", global.answer(for: "rate x 2")?.answer == "$100.00" && launcher.answer(for: "rate x 2") == nil))
        let total = engine.summary(engine.evaluate(lines(["rate x 8", "$100"]), definitions: found), mode: .sum)?.answer
        out.append(("a line that uses a global name still counts", total == "$500.00"))

        func placed(_ text: String, _ places: Int) -> String? {
            engine.evaluate([LineInput(id: UUID(), text: text, references: [], decimals: places)], definitions: .none)[0].answer
        }
        let one = [placed("10 / 3", 4), placed("12", 2), placed("2.6 km", 0)]
        out.append(("decimal places for one line: " + String(describing: one), one == ["3.3333", "12.00", "3 km"]))
        out.append(("decimal places for money and percentages", placed("$1,234.56", 0) == "$1,235" && placed("$5", 3) == "$5.000" && placed("50% of 3", 1) == "1.5" && placed("12.345%", 1) == "12.3%"))
        let mixed = engine.evaluate([LineInput(id: UUID(), text: "$10.004", references: [], decimals: 3), LineInput(id: UUID(), text: "$1", references: []), LineInput(id: UUID(), text: "total", references: [], decimals: 1)], definitions: .none)
        out.append(("places change what a line shows, not what it adds", mixed.map(\.answer) == ["$10.004", "$1.00", "$11.0"]))

        let hover = engine.evaluate(lines(["monthly rent = $1,900", "monthly rent x 12", "rate x 2"]), definitions: found)
        let first = hover[1].values.first
        out.append(("a name on a line carries what it stands for", first?.text == "$1,900.00" && first?.range == NSRange(location: 0, length: 12) && hover[2].values.first?.text == "$50.00"))

        let clocks = engine.evaluate(lines(["time in Tokyo", "3pm London in Tokyo", "Time spent: 3 hours", "9am + 30 min in total"]), definitions: .none).map(\.answer)
        out.append(("the clock of another place: " + String(describing: clocks), clocks[0] != nil && clocks[1] != nil && clocks[1] != "3:00 PM" && clocks[2] == "3 h" && clocks[3] == "9:30 AM"))
        let here = Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
        let there = ["Asia/Tokyo", "America/Los_Angeles"].compactMap { TimeZone(identifier: $0) }.map { zone -> String in
            var style = Date.FormatStyle(date: .omitted, time: .shortened)
            style.timeZone = zone
            return here.formatted(style)
        }
        let read = engine.evaluate(lines(["5pm in Tokyo", "17:00 in SF", "5 in Tokyo"]), definitions: .none).map(\.answer)
        out.append(("a time here, read in another place: " + String(describing: read), read[0] == there[0] && read[1] == there[1] && read[2] != there[0]))
        let leap = Calendar.current.nextDate(after: Calendar.current.startOfDay(for: Date()).addingTimeInterval(-1), matching: DateComponents(month: 2, day: 29), matchingPolicy: .strict)
        let days = leap.map { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: $0).day ?? -1 }
        let until = ["days until feb 29", "days until 29 february", "days until 02/29"].map { LauncherMath.answer(for: $0)?.text }
        out.append(("days until February 29 are to the next one there is: " + String(describing: until), days.map { until == Array(repeating: $0 == 0 ? "Today" : String($0) + ($0 == 1 ? " day" : " days"), count: 3) } ?? false))
        let dated = [launcher.answer(for: "June 20 + 3 weeks")?.answer, launcher.dateAnswer(for: "June 20 + 3 weeks")?.answer, launcher.dateAnswer(for: "2 + 2")?.answer, launcher.dateAnswer(for: "June 20")?.answer]
        out.append(("a sum with a date is the Launcher's last resort: " + String(describing: dated), dated == [nil, "11 July", nil, nil]))
        return out.map { (name: $0.0, ok: $0.1) }
    }

    /// A sheet read outside its window: lines copied with their answers, the forms a sheet is saved
    /// in, the lines of the Dock tile, and the names Escape finishes.
    @MainActor
    static func readingChecks(_ engine: TallyEngine) -> [(name: String, ok: Bool)] {
        var out: [(String, Bool)] = []
        var sheet = TallySheet(text: "# Trip <1>\nFlights: $1,240\nnights = 4\nhotel nights x $180\nsubtotal\n---\n// paid at the border\nVisa: $25 #fees\n")
        sheet.lines.append(TallyLine(text: "Each: " + TallyRefs.stored(sheet.lines[4].id) + " / 2"))
        sheet.lines.append(TallyLine(text: ""))
        let read = TallyReading.read(sheet, engine: engine, definitions: Definitions.none)
        let answers = read.rows.map(\.answer)
        let expected: [String?] = [nil, "$1,240.00", "4", "$720.00", "$1,960.00", nil, nil, "$25.00", nil, "$980.00", nil]
        out.append(("a sheet reads as its window shows it: " + String(describing: answers), read.title == "Trip <1>" && answers == expected))
        out.append(("a reference is written as the answer it shows: " + read.rows[9].text, read.rows[9].text == "Each: $1,960.00 / 2"))
        out.append(("the foot is read with the sheet: " + String(describing: read.total), read.total?.name == "Total" && read.total?.answer.hasPrefix("$") == true))

        func beside(_ text: String, _ answer: String) -> String { text.padding(toLength: 22, withPad: " ", startingAt: 0) + answer }
        let text = TallyExport.text(read).components(separatedBy: "\n")
        var column: Bool = text.count == 12
        if column {
            column = text[0] == "# Trip <1>" && text[1] == beside("Flights: $1,240", "$1,240.00") && text[5] == "---"
            column = column && text[9] == beside("Each: $1,960.00 / 2", "$980.00") && text[10].isEmpty && text[11].hasPrefix(beside("Total", "$"))
        }
        out.append(("lines are copied with their answers in a column", column))
        let some = TallyExport.text(read, lines: 1..<4)
        out.append(("chosen lines are copied without the foot", some == [beside("Flights: $1,240", "$1,240.00"), beside("nights = 4", "4"), beside("hotel nights x $180", "$720.00")].joined(separator: "\n")))
        out.append(("a sheet that shows no total is copied without one", !TallyExport.text(read, foot: false).contains("Total")))

        let html = TallyExport.html(read)
        out.append(("HTML escapes the text and holds no reference marks", html.contains("<title>Trip &lt;1&gt;</title>") && html.contains("Trip &lt;1&gt;</th>")
            && !html.contains("{ref:") && !html.contains(TallyRefs.mark) && !html.contains("<script")))
        out.append(("HTML has each answer beside its line and the foot", html.contains("<td class=\"a\">$1,960.00</td>") && html.contains("<tr class=\"s\">")
            && html.contains("<tfoot>") && !TallyExport.html(read, foot: false).contains("<tfoot>")))
        let pdf = TallyExport.pdf(read)
        let bytes: Int = pdf?.count ?? 0
        out.append(("PDF: " + String(bytes) + " bytes", bytes > 1000 && pdf?.prefix(4) == Data("%PDF".utf8)))
        var long = TallySheet(text: (1...140).map { "item " + String($0) + ": $" + String($0) }.joined(separator: "\n"))
        long.notation = false
        let longPDF: Data? = TallyExport.pdf(TallyReading.read(long, engine: engine, definitions: Definitions.none))
        let pages: Int = longPDF.flatMap { NSPDFImageRep(data: $0)?.pageCount } ?? 0
        out.append(("a long sheet goes onto more pages: " + String(pages), pages >= 2))
        let whole = TallyExport.image(read)
        let part = TallyExport.image(read, lines: 1..<4)
        let wide: Int = whole?.pixelsWide ?? 0
        let high: Int = whole?.pixelsHigh ?? 0
        let partHigh: Int = part?.pixelsHigh ?? 0
        let doubled: Bool = whole.map { CGFloat($0.pixelsWide) == $0.size.width * 2 } ?? false
        out.append(("lines as a picture, at twice the size", wide > 300 && partHigh > 60 && partHigh < high && doubled))
        out.append(("a file name from a title", TallyExport.fileName("Trip: a/b\n") == "Trip a b" && TallyExport.fileName(" .. ") == "Sheet" && TallyExport.fileName("") == "Sheet"))
        out.append(("a heading keeps a mark at its end", TallyReading.heading("## Plan C#  ") == "Plan C#" && TallyReading.heading("#") == ""))
        // A short line with a long answer: the picture is as wide as the answer needs.
        var lone = TallySheet(text: "a: $1,234,567,890,123.45")
        lone.notation = false
        let short = TallyReading.read(lone, engine: engine, definitions: Definitions.none)
        let shortWide: CGFloat = TallyExport.image(short, foot: false)?.size.width ?? 0
        let figure: String = short.rows.first?.answer ?? ""
        let needed: CGFloat = (figure as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: TallyPalette.size, weight: .semibold)]).width
        let kept = TallyPaper(rows: short.rows, total: nil, width: 200, answers: 180, size: TallyPalette.size, ink: .white, dim: .gray, rule: .gray, window: false, hairline: 1)
        out.append(("a long answer keeps its width in a narrow picture: " + figure + ", " + String(Int(shortWide)),
            figure == "$1,234,567,890,123.45" && shortWide >= 48 + 120 + needed && kept.answerWidth == 180))
        let tall = TallyExport.picture(TallyReading.read(TallySheet(text: (1...900).map { "item " + String($0) + ": $" + String($0) }.joined(separator: "\n")), engine: engine, definitions: Definitions.none))
        let tallRows: Int = tall?.rows ?? 0
        let tallHigh: Int = tall?.rep.pixelsHigh ?? 0
        out.append(("a very long sheet gives a picture of its first lines: " + String(tallRows) + " of " + String(tall?.asked ?? 0), tallRows > 100 && tallRows < 900 && tall?.asked == 900 && tallHigh <= 16000))
        let blank = TallyReading.read(TallySheet(text: "\n\n"), engine: engine, definitions: Definitions.none)
        out.append(("an empty sheet gives no picture", TallyExport.picture(blank) == nil))

        let tile = TallyTileSource.lines(read, count: 3)
        let labels: [String] = tile.map { TallyTileSource.label($0) }
        let figures: [String?] = tile.map(\.answer)
        out.append(("the Dock tile shows the last lines with answers: " + String(describing: labels), figures == ["$1,960.00", "$25.00", "$980.00"] && labels == ["subtotal", "Visa", "Each"]))

        let names = ["Monthly Rent", "rate", "#food"]
        out.append(("a name is offered as its line writes it", TallyCompletion.name(in: "Monthly Rent = $1,900") == "Monthly Rent" && TallyCompletion.name(in: "12 x 3") == nil
            && TallyCompletion.written(["monthly rent", "rate"], in: ["Monthly  Rent = $1,900", "x"]) == ["Monthly  Rent", "rate"]))
        out.append(("Escape finishes a name of several words", TallyCompletion.start(in: "2 x monthly re", names: names) == 4 && TallyCompletion.matches("monthly re", names: names) == ["Monthly Rent"]))
        out.append(("Escape finishes a word and a tag", TallyCompletion.start(in: "5 + ra", names: names) == 4 && TallyCompletion.matches("RA", names: names) == ["rate"]
            && TallyCompletion.start(in: "total of #fo", names: names) == 9 && TallyCompletion.matches("#fo", names: names) == ["#food"]))
        out.append(("nothing is offered where no name begins", TallyCompletion.start(in: "5 + xy", names: names) == nil && TallyCompletion.start(in: "rate", names: names) == nil
            && TallyCompletion.matches("rate", names: names).isEmpty))
        let near = ["total", "total rent", "rent", "refund", "#rent"]
        out.append(("Escape also offers the name a later word begins: " + String(describing: TallyCompletion.matches("total re", names: near)),
            TallyCompletion.matches("total re", names: near) == ["total rent", "total refund"] && TallyCompletion.matches("#re", names: near) == ["#rent"]
            && TallyCompletion.start(in: "5 x #zz", names: near) == nil))
        out.append(("the tags of a sheet", TallyCompletion.tags(in: ["# Heading", "$20 lunch #food", "total of #Food", "#fees_2 x", "a#b"]) == ["#food", "#fees_2"]))

        // How to Use in Settings > Calculator: the answers its sheet shows, that its lines also read where
        // a comma is the decimal mark, and the name of the sheet its button makes.
        let howTo = TallyHowTo.read(locale: Locale(identifier: "en_US"))
        let howToAnswers = howTo.rows.map(\.answer)
        let howToExpected: [String?] = [nil, "$1,240.00", "4", "$720.00", "$1,960.00", "$2,116.80", "3.11 mi", "11 July", "12:15 PM"]
        out.append(("How to Use shows these answers: " + String(describing: howToAnswers) + ", total " + (howTo.total ?? "none"),
            howToAnswers == howToExpected && howTo.total == "$2,116.80"))
        let comma = TallyHowTo.read(locale: Locale(identifier: "de_DE"))
        out.append(("How to Use reads where a comma is the decimal mark: " + String(describing: comma.rows.map(\.answer)),
            comma.rows.dropFirst().allSatisfy { $0.answer != nil } && comma.total != nil))
        out.append(("the sheet of How to Use is named after its heading", TallySheet(text: TallyHowTo.text).title == "Trip to Da Nang"))
        return out.map { (name: $0.0, ok: $0.1) }
    }

    /// "Perch --calc '$100 in EUR'": one answer, worked out as a sheet line is, then quits.
    @MainActor
    private static func calc(_ typed: String) -> Never {
        var engine = TallyEngine.shared
        engine.notation = false
        func answer() -> LineResult {
            engine.evaluate([LineInput(id: UUID(), text: typed, references: [])], definitions: engine.definitions)[0]
        }
        var found = answer()
        // A currency Perch holds no rate for yet: fetch the rates, and wait a little for them.
        if found.waitsForRates {
            CurrencyRates.shared.refreshIfOld()
            let deadline = Date().addingTimeInterval(10)
            while found.waitsForRates, Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.2))
                engine.rates = CurrencyRates.shared.rates
                found = answer()
            }
        }
        if let text = found.answer {
            print(text)
            exit(0)
        }
        FileHandle.standardError.write(Data((found.waitsForRates ? "No exchange rate yet.\n" : "No answer.\n").utf8))
        exit(1)
    }

    /// Runs the table when the command line asks for it, then quits with 0 or 1.
    @MainActor
    static func run() -> Bool {
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--calc") {
            calc(args[(at + 1)...].joined(separator: " "))
        }
        // Pictures of the window with fixed sheets, for checking the layout by eye.
        if let at = args.firstIndex(of: "--tally-shot") {
            let directory = at + 1 < args.count && !args[at + 1].hasPrefix("--") ? args[at + 1] : NSTemporaryDirectory() + "tally-shots"
            TallyWindow.shared.snapshot(to: directory)
            return true
        }
        guard args.contains("--calc-check") else { return false }
        let all = args.contains("--all")
        let verbose = args.contains("--verbose")
        let engine = TallyEngine(rates: rates, locale: Locale(identifier: "en_US"))
        // The Launcher shows whole numbers, as Calculator always did: "₫1,143,000", not "₫1.14M".
        let launcher = TallyEngine(rates: rates, locale: Locale(identifier: "en_US"), notation: false)
        var passed = 0
        var failed = 0
        var skipped = 0
        print("Calculator check, phase " + String(phase) + ", US English, fixed rates")
        for group in groups {
            guard all || group.phase <= phase else {
                skipped += group.rows.count
                continue
            }
            let answers: [String?] = group.launcher
                ? group.rows.map { launcher.answer(for: $0.input)?.answer }
                : engine.evaluate(group.rows.map { LineInput(id: UUID(), text: $0.input, references: []) }, definitions: .none).map(\.answer)
            var good = 0
            var lines: [String] = []
            for (row, got) in zip(group.rows, answers) {
                let ok = matches(row.expect, got)
                if ok { good += 1 }
                if !ok || verbose {
                    lines.append((ok ? "  ok    " : "  FAIL  ") + row.input + "  ->  " + (got ?? "no answer") + (ok ? "" : ", expected " + describe(row.expect)))
                }
            }
            print(group.name + (group.phase > phase ? " (phase " + String(group.phase) + ")" : "") + "  " + String(good) + "/" + String(group.rows.count))
            lines.forEach { print($0) }
            if group.phase <= phase {
                passed += good
                failed += group.rows.count - good
            }
        }
        let foot = footChecks(engine)
        let footGood = foot.filter(\.ok).count
        print("The total at the foot  " + String(footGood) + "/" + String(foot.count))
        for row in foot where !row.ok || verbose { print((row.ok ? "  ok    " : "  FAIL  ") + row.name) }
        passed += footGood
        failed += foot.count - footGood
        let store = storeChecks()
        let storeGood = store.filter(\.ok).count
        print("Sheets and their file  " + String(storeGood) + "/" + String(store.count))
        for row in store where !row.ok || verbose { print((row.ok ? "  ok    " : "  FAIL  ") + row.name) }
        passed += storeGood
        failed += store.count - storeGood
        let scratch = scratchChecks()
        let scratchGood = scratch.filter(\.ok).count
        print("Scratchpad's pads  " + String(scratchGood) + "/" + String(scratch.count))
        for row in scratch where !row.ok || verbose { print((row.ok ? "  ok    " : "  FAIL  ") + row.name) }
        passed += scratchGood
        failed += scratch.count - scratchGood
        let defined = definitionChecks(engine, launcher)
        let definedGood = defined.filter(\.ok).count
        print("Definitions, decimal places, hover and clocks  " + String(definedGood) + "/" + String(defined.count))
        for row in defined where !row.ok || verbose { print((row.ok ? "  ok    " : "  FAIL  ") + row.name) }
        passed += definedGood
        failed += defined.count - definedGood
        let reading = readingChecks(engine)
        let readingGood = reading.filter(\.ok).count
        print("Reading, copying, saving and completing  " + String(readingGood) + "/" + String(reading.count))
        for row in reading where !row.ok || verbose { print((row.ok ? "  ok    " : "  FAIL  ") + row.name) }
        passed += readingGood
        failed += reading.count - readingGood
        let refs = referenceChecks(engine)
        let refsGood = refs.filter(\.ok).count
        print("References  " + String(refsGood) + "/" + String(refs.count))
        for row in refs where !row.ok || verbose { print((row.ok ? "  ok    " : "  FAIL  ") + row.name) }
        passed += refsGood
        failed += refs.count - refsGood
        let sample = groups.filter { $0.phase <= phase && !$0.launcher }.flatMap(\.rows).map(\.input)
        let sheet = (0..<300).map { LineInput(id: UUID(), text: sample[$0 % sample.count], references: []) }
        _ = engine.evaluate(sheet, definitions: .none)
        let start = Date()
        for _ in 0..<5 { _ = engine.evaluate(sheet, definitions: .none) }
        let ms = Date().timeIntervalSince(start) / 5 * 1000
        print(String(format: "A sheet of 300 lines: %.2f ms (target under 5 ms)", ms))
        if args.contains("--bench") {
            // Works the sheet out for a while longer, so a profiler can watch where the time goes.
            let until = Date().addingTimeInterval(12)
            while Date() < until { _ = engine.evaluate(sheet, definitions: .none) }
        }
        print(failed == 0 ? "All " + String(passed) + " checks passed" : String(failed) + " of " + String(passed + failed) + " checks failed")
        if skipped > 0 { print(String(skipped) + " rows of later phases skipped; --all runs them") }
        exit(failed == 0 ? 0 : 1)
    }
}
