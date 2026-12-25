# State tool

The State tool shows each piece of state: its status (data, loading, error,
disposed), how often it changed, and its last 5 values, masked.

**The kit depends on none of these libraries.** It never imports Riverpod,
Bloc, Provider or GetX, so nothing is downloaded or compiled for a library
you don't use. Use any of them, several at once, or none:

| You use | What to do | Snippet |
|---|---|---|
| Riverpod 2 or 3 | `dart run devscope:setup` writes the observer; add it to the root `ProviderScope` | `ProviderScope(observers: devScopeProviderObservers(), child: const MyApp())` |
| Bloc / Cubit | The setup writes a global observer that `configureDevScope()` installs, or watch one instance | `DebugStateLog.instance.watch(cartCubit)` |
| Provider (`ChangeNotifier`) | Watch each notifier | `DebugStateLog.instance.watch(cartModel, read: () => cartModel.items)` |
| GetX | Watch an `Rx` value or a controller | `DebugStateLog.instance.watch(count, label: 'count')` |
| `ValueNotifier` or `Stream` | Watch it | `DebugStateLog.instance.watch(themeNotifier)` |
| `setState` | Mix `DebugStateTracking` into the `State` | `class _CheckoutState extends State<Checkout> with DebugStateTracking` |
| No state management | Nothing | |

`watch` returns a function that stops following the source; call it if the
source outlives the screen. Everything here does nothing in release builds.

**The observers the setup writes.** `debug_provider_observer.dart`
(Riverpod 2 or 3, from your `pubspec.lock`) and `debug_bloc_observer.dart`
(bloc 8.1 to 9.x) are your files. Both take:

- `include`: a filter; only what it returns true for is recorded.
- `ignore`: names or type names to leave out (`'routerProvider'`,
  `'AuthBloc'`).
- `summarize`: what the tool shows for a value or state.

The Bloc observer also takes `statusOf`, and passes every callback on to
the observer set before it (`parent`), so your own logging or crash
reporting keeps working. `configureDevScope()` calls
`useDevScopeBlocObserver()`, which wraps `Bloc.observer` once: set yours
first. An `include`, `summarize` or `statusOf` that throws is recorded as
that entry's error, never thrown into your app.

```dart
ProviderScope(
  observers: devScopeProviderObservers(ignore: ['routerProvider']),
  child: const MyApp(),
)

// In devscope_setup.dart:
useDevScopeBlocObserver(include: (bloc) => bloc is! TickerCubit);
```

**setState**

```dart
class _CheckoutScreenState extends State<CheckoutScreen>
    with DebugStateTracking {
  int itemCount = 0;

  @override
  Object? get debugStateValue => 'items: $itemCount';
}
```

The screen is recorded when it starts, after each `setState`, and when it
is disposed.

**Streams.** `watch` also takes a broadcast `Stream`. A single-subscription
stream throws an `ArgumentError`, because listening would take the app's
only listener. Use `stream.asBroadcastStream()`.

**How values show**

- The label is the source's type (`CartCubit`) unless you pass `label`.
- A value whose type ends in `Loading` or `InProgress` shows as loading;
  one ending in `Failure`, `Failed` or `Error` shows as an error. For other
  naming, pass `statusOf: (value) => ...` returning a `DebugStateStatus`.
- Values show as their masked `toString()`, cut to 2000 characters. Give
  models that print personal data their own `toString()`, or pass `read`.
- For anything else, call `recordValue`, `recordError` and
  `recordDisposed` on `DebugStateLog.instance` yourself. All of them do
  nothing when the kit is off.
- The State tool does not keep your state objects alive.
- Bug reports carry state names and statuses only, never values.
