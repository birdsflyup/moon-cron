///|
/// A calendar timestamp (minute precision) used by `moon-cron`.
#derive(Eq, Debug)
pub struct DateTime {
  year : Int32
  month : Int32 // 1..12
  day : Int32 // 1..31
  hour : Int32 // 0..23
  minute : Int32 // 0..59
}

///|
pub fn DateTime::new(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
) -> DateTime {
  { year, month, day, hour, minute, }
}

///|
/// Returns true if `year` is a Gregorian leap year.
pub fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
/// Returns the number of days in `(year, month)`.
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Returns day of week using Sakamoto's algorithm: 0 = Sunday, ..., 6 = Saturday.
pub fn day_of_week(year : Int32, month : Int32, day : Int32) -> Int32 {
  let t = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
  let y = if month < 3 { year - 1 } else { year }
  (y + y / 4 - y / 100 + y / 400 + t[month - 1] + day) % 7
}

///|
/// Returns the next minute after `dt`.
pub fn DateTime::next_minute(self : DateTime) -> DateTime {
  let mut y = self.year
  let mut mo = self.month
  let mut d = self.day
  let mut h = self.hour
  let mut mi = self.minute + 1
  if mi >= 60 {
    mi = 0
    h += 1
  }
  if h >= 24 {
    h = 0
    d += 1
  }
  let dim = days_in_month(y, mo)
  if d > dim {
    d = 1
    mo += 1
  }
  if mo > 12 {
    mo = 1
    y += 1
  }
  DateTime::new(y, mo, d, h, mi)
}

///|
/// Parsed 5-field standard Cron expression.
pub struct CronExpr {
  minutes : Array[Bool] // length 60 (0..59)
  hours : Array[Bool] // length 24 (0..23)
  days_of_month : Array[Bool] // length 32 (1..31)
  months : Array[Bool] // length 13 (1..12)
  days_of_week : Array[Bool] // length 7 (0..6, 0=Sun)
  dom_is_wildcard : Bool
  dow_is_wildcard : Bool
  raw : String
}

///|
fn split_by_char(s : String, sep : Char) -> Array[String] {
  let result : Array[String] = []
  let buf = StringBuilder()
  for c in s {
    if c == sep {
      result.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c)
    }
  }
  result.push(buf.to_string())
  result
}

///|
fn split_whitespace(s : String) -> Array[String] {
  let result : Array[String] = []
  let buf = StringBuilder()
  for c in s {
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      let part = buf.to_string()
      if part.length() > 0 {
        result.push(part)
        buf.reset()
      }
    } else {
      buf.write_char(c)
    }
  }
  let last = buf.to_string()
  if last.length() > 0 {
    result.push(last)
  }
  result
}

///|
fn to_upper_ascii(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    let code = c.to_int()
    if code >= 97 && code <= 122 {
      buf.write_char((code - 32).unsafe_to_char())
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn parse_uint(s : String) -> Result[Int32, String] {
  if s.length() == 0 {
    return Err("empty number")
  }
  let mut acc = 0
  for c in s {
    let code = c.to_int()
    if code < 48 || code > 57 {
      return Err("invalid integer: " + s)
    }
    acc = acc * 10 + (code - 48)
  }
  Ok(acc)
}

///|
fn resolve_month_name(s : String) -> Int32? {
  match to_upper_ascii(s) {
    "JAN" => Some(1)
    "FEB" => Some(2)
    "MAR" => Some(3)
    "APR" => Some(4)
    "MAY" => Some(5)
    "JUN" => Some(6)
    "JUL" => Some(7)
    "AUG" => Some(8)
    "SEP" => Some(9)
    "OCT" => Some(10)
    "NOV" => Some(11)
    "DEC" => Some(12)
    _ => None
  }
}

///|
fn resolve_dow_name(s : String) -> Int32? {
  match to_upper_ascii(s) {
    "SUN" => Some(0)
    "MON" => Some(1)
    "TUE" => Some(2)
    "WED" => Some(3)
    "THU" => Some(4)
    "FRI" => Some(5)
    "SAT" => Some(6)
    _ => None
  }
}

///|
fn parse_value(
  token : String,
  min : Int32,
  max : Int32,
  allow_7_as_sun : Bool,
  is_month : Bool,
  is_dow : Bool,
) -> Result[Int32, String] {
  let mapped = if is_month {
    resolve_month_name(token)
  } else if is_dow {
    resolve_dow_name(token)
  } else {
    None
  }
  let v = match mapped {
    Some(n) => n
    None =>
      match parse_uint(token) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
  }
  let normalized = if allow_7_as_sun && v == 7 { 0 } else { v }
  if normalized < min || normalized > max {
    return Err("value out of range: " + token)
  }
  Ok(normalized)
}

///|
fn parse_field(
  field : String,
  min : Int32,
  max : Int32,
  size : Int32,
  allow_7_as_sun : Bool,
  is_month : Bool,
  is_dow : Bool,
) -> Result[Array[Bool], String] {
  let bits = Array::make(size, false)
  let items = split_by_char(field, ',')
  for item in items {
    if item.length() == 0 {
      return Err("empty list item in field: " + field)
    }
    let step_parts = split_by_char(item, '/')
    if step_parts.length() > 2 {
      return Err("invalid step syntax: " + item)
    }
    let step = if step_parts.length() == 2 {
      match parse_uint(step_parts[1]) {
        Ok(n) =>
          if n <= 0 {
            return Err("step must be > 0: " + item)
          } else {
            n
          }
        Err(e) => return Err(e)
      }
    } else {
      1
    }
    let range_str = step_parts[0]
    let (start, end) = if range_str == "*" {
      (min, max)
    } else {
      let bounds = split_by_char(range_str, '-')
      if bounds.length() == 1 {
        let single = match
          parse_value(bounds[0], min, max, allow_7_as_sun, is_month, is_dow) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if step_parts.length() == 2 {
          (single, max)
        } else {
          (single, single)
        }
      } else if bounds.length() == 2 {
        let lo = match
          parse_value(bounds[0], min, max, allow_7_as_sun, is_month, is_dow) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let hi = match
          parse_value(bounds[1], min, max, allow_7_as_sun, is_month, is_dow) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if lo > hi {
          return Err("range start > end: " + range_str)
        }
        (lo, hi)
      } else {
        return Err("invalid range syntax: " + range_str)
      }
    }
    let mut i = start
    while i <= end {
      bits[i] = true
      i += step
    }
  }
  Ok(bits)
}

///|
fn expand_macro(input : String) -> String {
  match input {
    "@yearly" | "@annually" => "0 0 1 1 *"
    "@monthly" => "0 0 1 * *"
    "@weekly" => "0 0 * * 0"
    "@daily" | "@midnight" => "0 0 * * *"
    "@hourly" => "0 * * * *"
    _ => input
  }
}

///|
/// Parses a standard 5-field cron expression or macro (`@daily`, `@hourly`, etc.).
pub fn parse(input : String) -> Result[CronExpr, String] {
  let parts_raw = split_whitespace(input)
  if parts_raw.length() == 0 {
    return Err("empty cron expression")
  }
  let expanded = if parts_raw.length() == 1 {
    expand_macro(parts_raw[0])
  } else {
    input
  }
  let fields = split_whitespace(expanded)
  if fields.length() != 5 {
    return Err("expected 5 cron fields, got " + fields.length().to_string())
  }
  let minutes = match parse_field(fields[0], 0, 59, 60, false, false, false) {
    Ok(b) => b
    Err(e) => return Err("minute: " + e)
  }
  let hours = match parse_field(fields[1], 0, 23, 24, false, false, false) {
    Ok(b) => b
    Err(e) => return Err("hour: " + e)
  }
  let days_of_month = match
    parse_field(fields[2], 1, 31, 32, false, false, false) {
    Ok(b) => b
    Err(e) => return Err("day-of-month: " + e)
  }
  let months = match parse_field(fields[3], 1, 12, 13, false, true, false) {
    Ok(b) => b
    Err(e) => return Err("month: " + e)
  }
  let days_of_week = match parse_field(fields[4], 0, 6, 7, true, false, true) {
    Ok(b) => b
    Err(e) => return Err("day-of-week: " + e)
  }
  Ok({
    minutes,
    hours,
    days_of_month,
    months,
    days_of_week,
    dom_is_wildcard: fields[2] == "*",
    dow_is_wildcard: fields[4] == "*",
    raw: input,
  })
}

///|
/// Returns true if `dt` matches this cron expression.
/// Uses standard Vixie cron semantics: when both day-of-month and day-of-week
/// are restricted (neither is `*`), matching EITHER satisfies the day check.
pub fn CronExpr::matches(self : CronExpr, dt : DateTime) -> Bool {
  if !self.months[dt.month] {
    return false
  }
  if !self.hours[dt.hour] {
    return false
  }
  if !self.minutes[dt.minute] {
    return false
  }
  let dow = day_of_week(dt.year, dt.month, dt.day)
  let dom_match = self.days_of_month[dt.day]
  let dow_match = self.days_of_week[dow]
  if !self.dom_is_wildcard && !self.dow_is_wildcard {
    dom_match || dow_match
  } else {
    dom_match && dow_match
  }
}

///|
/// Finds the first matching `DateTime` strictly after `after` (searches up to 4 years).
pub fn CronExpr::next_run(self : CronExpr, after : DateTime) -> DateTime? {
  let mut cursor = after.next_minute()
  let max_year = after.year + 4
  while cursor.year <= max_year {
    if !self.months[cursor.month] {
      cursor = DateTime::new(
        if cursor.month == 12 {
          cursor.year + 1
        } else {
          cursor.year
        },
        if cursor.month == 12 {
          1
        } else {
          cursor.month + 1
        },
        1,
        0,
        0,
      )
      continue
    }
    if self.matches(cursor) {
      return Some(cursor)
    }
    cursor = cursor.next_minute()
  }
  None
}

///|
/// Returns up to `count` upcoming trigger timestamps strictly after `after`.
pub fn CronExpr::next_runs(
  self : CronExpr,
  after : DateTime,
  count : Int32,
) -> Array[DateTime] {
  let out : Array[DateTime] = []
  let mut current = after
  let mut i = 0
  while i < count {
    match self.next_run(current) {
      Some(next) => {
        out.push(next)
        current = next
      }
      None => break
    }
    i += 1
  }
  out
}
