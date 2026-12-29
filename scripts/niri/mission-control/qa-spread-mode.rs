// Link to the built production Niri, niri-config and Smithay libraries.
// This drives the actual compositor layout without needing a physical touchpad.
use niri::animation::Clock;
use niri::input::mission_control::{MissionControlSwipe, SwipeMotion};
use niri::layout::Layout;
use niri::window::Mapped;
use niri_config::{Config, OutputName};
use smithay::output::{Mode, Output, PhysicalProperties, Subpixel};
use std::time::Duration;

fn output() -> Output {
    let output = Output::new(
        "qa".into(),
        PhysicalProperties {
            size: (1920, 1080).into(),
            subpixel: Subpixel::Unknown,
            make: String::new(),
            model: String::new(),
            serial_number: String::new(),
        },
    );
    output.change_current_state(
        Some(Mode {
            size: (1920, 1080).into(),
            refresh: 60000,
        }),
        None,
        None,
        None,
    );
    output.user_data().insert_if_missing(|| OutputName {
        connector: "qa".into(),
        make: None,
        model: None,
        serial: None,
    });
    output
}

fn complete(layout: &mut Layout<Mapped>) {
    let mut clock = layout.clock().clone();
    clock.set_complete_instantly(true);
    layout.advance_animations();
    clock.set_complete_instantly(false);
}

fn check(layout: &Layout<Mapped>, open: bool) {
    assert_eq!(layout.is_overview_open(), open);
    assert!(
        (layout.overview_zoom() - if open { 0.5 } else { 1. }).abs() < 1e-6,
        "overview_zoom={}",
        layout.overview_zoom()
    );
}

fn swipe(layout: &mut Layout<Mapped>, deltas: &[f64], cancelled: bool, time: &mut u64) {
    let mut state = MissionControlSwipe::new(false);
    for dy in deltas {
        *time += 20;
        let mut clock = layout.clock().clone();
        clock.set_unadjusted(Duration::from_millis(*time));
        let motion = state.motion(0., *dy, layout.is_overview_open());
        match motion {
            SwipeMotion::BeginOverview { delta } => {
                layout.spread_gesture_begin();
                assert!(layout
                    .overview_gesture_update(delta, Duration::from_millis(*time))
                    .is_some());
            }
            SwipeMotion::Overview { delta } => {
                assert!(layout
                    .overview_gesture_update(delta, Duration::from_millis(*time))
                    .is_some());
            }
            SwipeMotion::Wait => (),
            _ => panic!("vertical swipe must not switch columns"),
        }
    }
    if let MissionControlSwipe::Overview { was_open } = state {
        *time += 20;
        let mut clock = layout.clock().clone();
        clock.set_unadjusted(Duration::from_millis(*time));
        if cancelled {
            assert!(layout.overview_gesture_cancel(was_open));
        } else {
            assert!(layout.overview_gesture_end());
        }
    }
    complete(layout);
}

fn main() {
    let mut layout =
        Layout::<Mapped>::with_options(Clock::with_time(Duration::ZERO), Default::default());
    layout.add_output(output(), None);
    let mut time = 0;
    check(&layout, false);
    swipe(
        &mut layout,
        &[-5., -12., -60., -60., -60., -60.],
        false,
        &mut time,
    );
    check(&layout, true);
    println!("PASS physical upwards direction opens native overview");
    swipe(&mut layout, &[-80., -80., -80.], false, &mut time);
    check(&layout, true);
    println!("PASS upward swipe when already open does not overscroll");
    swipe(
        &mut layout,
        &[5., 12., 60., 60., 60., 60.],
        false,
        &mut time,
    );
    check(&layout, false);
    println!("PASS physical downwards direction closes native overview");
    swipe(&mut layout, &[80., 80., 80.], false, &mut time);
    check(&layout, false);
    println!("PASS downward swipe when closed remains closed");
    swipe(&mut layout, &[-5., -3.], false, &mut time);
    check(&layout, false);
    println!("PASS sub-threshold jitter does not open overview");
    swipe(&mut layout, &[-60., -60.], true, &mut time);
    check(&layout, false);
    println!("PASS cancelled open restores closed layout");
    assert!(layout.open_overview());
    complete(&mut layout);
    check(&layout, true);
    swipe(&mut layout, &[60., 60.], true, &mut time);
    check(&layout, true);
    println!("PASS cancelled close restores open layout");
    assert!(layout.close_overview());
    complete(&mut layout);
    check(&layout, false);
    assert!(!layout.overview_gesture_cancel(true));
    println!("PASS keyboard overview and unrelated gesture cancellation");
    for (source, want) in [
        ("", false),
        ("gestures { three-finger-overview true; }", true),
        ("gestures { three-finger-overview false; }", false),
    ] {
        assert_eq!(
            Config::parse_mem(source)
                .unwrap()
                .gestures
                .three_finger_overview,
            want
        );
    }
    println!("PASS patched settings parser default/enable/disable");
    let config = Config::parse_mem("overview { spread true; }").unwrap();
    assert!(config.overview.spread);
    assert!(!Config::parse_mem("").unwrap().overview.spread);
    assert!(
        !Config::parse_mem("overview { spread false; }")
            .unwrap()
            .overview
            .spread
    );
    let mut spread = Layout::<Mapped>::new(Clock::with_time(Duration::ZERO), &config);
    spread.add_output(output(), None);
    let mut time = 0;
    swipe(
        &mut spread,
        &[-5., -12., -60., -60., -60., -60.],
        false,
        &mut time,
    );
    assert!(spread.is_spread_overview());
    swipe(
        &mut spread,
        &[5., 12., 60., 60., 60., 60.],
        false,
        &mut time,
    );
    assert!(!spread.is_overview_open());
    assert!(!spread.is_spread_overview());
    swipe(&mut spread, &[-60., -60.], true, &mut time);
    assert!(!spread.is_overview_open());
    assert!(!spread.is_spread_overview());
    spread.overview_gesture_begin();
    assert!(spread
        .overview_gesture_update(300., Duration::from_millis(time + 20))
        .is_some());
    assert!(spread.overview_gesture_end());
    complete(&mut spread);
    assert!(spread.is_overview_open());
    assert!(!spread.is_spread_overview());
    spread.close_overview();
    complete(&mut spread);
    spread.open_overview();
    complete(&mut spread);
    assert!(spread.is_spread_overview());
    spread.close_overview();
    complete(&mut spread);
    assert!(!spread.is_overview_open());
    println!("PASS spread opt-in, three finger spread open/close/cancel, stock native four-finger path independent, keyboard/IPC spread");
}
