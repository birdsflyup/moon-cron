///|
fn is_err(r : Result[@src.CronExpr, String]) -> Bool {
  match r {
    Err(_) => true
    Ok(_) => false
  }
}

///|
test "parse weekday 9am" {
  let expr = match @src.parse("0 9 * * 1-5") {
    Ok(e) => e
    Err(e) => fail(e)
  }
  // 2026-12-25 is Friday (dow = 5)
  assert_eq(@src.day_of_week(2026, 12, 25), 5)
  assert_true(expr.matches(@src.DateTime::new(2026, 12, 25, 9, 0)))
  assert_false(expr.matches(@src.DateTime::new(2026, 12, 26, 9, 0))) // Saturday
  assert_false(expr.matches(@src.DateTime::new(2026, 12, 27, 9, 0))) // Sunday
  assert_true(expr.matches(@src.DateTime::new(2026, 12, 28, 9, 0))) // Monday
}

///|
test "next_run skips weekend" {
  let expr = match @src.parse("0 9 * * 1-5") {
    Ok(e) => e
    Err(e) => fail(e)
  }
  let after = @src.DateTime::new(2026, 12, 25, 9, 0)
  assert_eq(expr.next_run(after), Some(@src.DateTime::new(2026, 12, 28, 9, 0)))
}

///|
test "step and list syntax" {
  let expr = match @src.parse("*/15 8-10 1,15 * *") {
    Ok(e) => e
    Err(e) => fail(e)
  }
  let runs = expr.next_runs(@src.DateTime::new(2027, 1, 1, 8, 0), 3)
  assert_eq(runs.length(), 3)
  assert_eq(runs[0], @src.DateTime::new(2027, 1, 1, 8, 15))
  assert_eq(runs[1], @src.DateTime::new(2027, 1, 1, 8, 30))
  assert_eq(runs[2], @src.DateTime::new(2027, 1, 1, 8, 45))
}

///|
test "macros and named fields" {
  let hourly = match @src.parse("@hourly") {
    Ok(e) => e
    Err(e) => fail(e)
  }
  assert_eq(
    hourly.next_run(@src.DateTime::new(2026, 12, 25, 14, 59)),
    Some(@src.DateTime::new(2026, 12, 25, 15, 0)),
  )
  let named = match @src.parse("30 10 * JAN MON") {
    Ok(e) => e
    Err(e) => fail(e)
  }
  assert_true(named.matches(@src.DateTime::new(2027, 1, 4, 10, 30)))
}

///|
test "leap year handling" {
  assert_true(@src.is_leap_year(2024))
  assert_false(@src.is_leap_year(2026))
  assert_true(@src.is_leap_year(2000))
  assert_false(@src.is_leap_year(1900))
  let expr = match @src.parse("0 0 29 2 *") {
    Ok(e) => e
    Err(e) => fail(e)
  }
  assert_eq(
    expr.next_run(@src.DateTime::new(2026, 12, 25, 0, 0)),
    Some(@src.DateTime::new(2028, 2, 29, 0, 0)),
  )
}

///|
test "invalid expressions rejected" {
  assert_true(is_err(@src.parse("")))
  assert_true(is_err(@src.parse("0 9 * *")))
  assert_true(is_err(@src.parse("60 9 * * *")))
  assert_true(is_err(@src.parse("0 25 * * *")))
  assert_true(is_err(@src.parse("*/0 * * * *")))
  assert_true(is_err(@src.parse("10-5 * * * *")))
}
