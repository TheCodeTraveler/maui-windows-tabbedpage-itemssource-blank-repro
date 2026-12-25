# .NET MAUI on Windows: tabs from ItemsSource are blank after switching tabs

```csharp
new TabbedPage
{
	ItemTemplate = new DataTemplate(CreateTab),
	ItemsSource = new[] { "One", "Two", "Three" }
}
```

The first tab shows its content. After a click on any other tab, the page is blank, and it stays blank when you go back to the first tab.

Issue: https://github.com/dotnet/maui/issues/42447

## Run it

On Windows, with a .NET 11 SDK and the .NET MAUI workload:

```sh
dotnet run -c Release
```

Then click the tabs. The two buttons select a tab in code, and replace `ItemsSource`. The environment variable `REPRO_CASE` picks another case (`control` or `workaround`).

## Cases

| Case | Code | Expected in CI |
| --- | --- | --- |
| `bug` | `ItemsSource` and `ItemTemplate` | **Blank after each tab switch** |
| `control` | The same pages, added to `Children` | Every tab shows its content |
| `workaround` | `bug`, with the handler's `SelectedItem` mapping replaced by one that does nothing | Every tab shows its content |

The workflow uses the mouse, reads what each page shows with UI Automation, and is green only when every result matches. It also runs `bug` with older .NET MAUI versions: the tabs work in 10.0.20, and are blank in 10.0.30 and later.

Two more results on 11.0.20:

- Selecting a tab in code (`SelectedItem = "Three"`) works, so a test has to click a tab to see the bug.
- **Don't use the workaround in an app that replaces `ItemsSource`:** when the first tab is selected, the old page stays on the screen, without its text. Without the workaround, the new page shows.
