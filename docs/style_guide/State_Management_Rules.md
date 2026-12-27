# Screen state in Trovara

- A stateless feature view creates its BaseViewModel through ViewModelProvider from `lib/core/base/`. Pass the model to a private content widget in a Dart part. Give child widgets the values and callbacks they need.
- Put screen state and asynchronous actions in the ViewModel. Expose read-only state, including loading and failure. Notify once per coherent transition. Keep transient focus or animation state with its owner.
- Delegate domain operations to services. Views never call services or repositories. Keep widgets out of ViewModels. Use go_router and check context.mounted after asynchronous gaps.
- Unsubscribe from listeners and dispose owned resources. Guard against late completions after disposal or an account change. Test success, failure and any overlapping requests that could replace newer state.
