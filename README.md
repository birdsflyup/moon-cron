# moon-cron

Zero-dependency standard **5-field Cron expression parser, validator, matcher, and next-run calculator** written in pure MoonBit.

## Features

- Standard 5-field syntax: `minute hour day-of-month month day-of-week`
- Wildcards (`*`), single values (`5`), ranges (`1-5`), steps (`*/15`, `10-30/5`), and lists (`1,15,30`)
- Shorthand macros: `@yearly`, `@annually`, `@monthly`, `@weekly`, `@daily`, `@midnight`, `@hourly`
- Named months (`JAN`-`DEC`) and weekdays (`SUN`-`SAT`)
- Calendar-aware matching (`DateTime` with leap-year handling)
- Next N trigger timestamps calculation (`next_run`, `next_runs`)
- Clear, structured error reporting (`CronError`)

## Quick Start

```moonbit
let expr = match @moon_cron.parse("0 9 * * 1-5") {
  Ok(e) => e
  Err(msg) => abort(msg)
}

let now = @moon_cron.DateTime::new(2026, 12, 25, 8, 30)
let next = expr.next_run(now)
// Some(DateTime { year: 2026, month: 12, day: 25, hour: 9, minute: 0 })
```

## License

MIT
