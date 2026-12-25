using Microsoft.Maui.Handlers;

namespace Repro;

public static class MauiProgram
{
	public static MauiApp CreateMauiApp() => MauiApp.CreateBuilder().UseMauiApp<App>().Build();
}

public class App : Application
{
	static readonly string[] items = ["One", "Two", "Three"];

	static int createdPages;

	// CI picks the case; a plain run shows the bug
	static readonly string reproCase = Environment.GetEnvironmentVariable("REPRO_CASE") ?? "bug";

	protected override Window CreateWindow(IActivationState? activationState) => new(reproCase switch
	{
		"bug" => CreateTabsFromItemsSource(),
		"control" => CreateTabsFromChildren(),
		"workaround" => CreateTabsFromItemsSourceWithWorkaround(),
		_ => throw new ArgumentException($"Unknown case: {reproCase}")
	});

	static TabbedPage ShownTabs => (TabbedPage)Current!.Windows[0].Page!;

	static TabbedPage CreateTabsFromItemsSource() => new()
	{
		ItemTemplate = new DataTemplate(CreateTab),
		ItemsSource = items
	};

	static TabbedPage CreateTabsFromChildren()
	{
		var tabbedPage = new TabbedPage();
		foreach (var item in items)
		{
			var tab = CreateTab();
			tab.BindingContext = item;
			tabbedPage.Children.Add(tab);
		}

		return tabbedPage;
	}

	static TabbedPage CreateTabsFromItemsSourceWithWorkaround()
	{
		// The new page would go into the old WinUI page before the tab change navigates to a new one
		TabbedViewHandler.Mapper.ModifyMapping(nameof(TabbedPage.SelectedItem), static (_, _, _) => { });

		return CreateTabsFromItemsSource();
	}

	static ContentPage CreateTab()
	{
		var label = new Label { FontSize = 32, Margin = 24 };
		label.SetBinding(Label.TextProperty, static (string item) => item, stringFormat: "Content of {0}");

		// Without a binding: tells which page is on the screen, also when the page has lost its item
		var numberLabel = new Label { Text = $"Page number {++createdPages}" };

		var selectButton = new Button { Text = "Select Three in code" };
		selectButton.Clicked += static (_, _) => ShownTabs.SelectedItem = "Three";

		var replaceButton = new Button { Text = "Replace ItemsSource" };
		replaceButton.Clicked += static (_, _) => ShownTabs.ItemsSource = new[] { "Four", "Five" };

		var page = new ContentPage { Content = new VerticalStackLayout { label, numberLabel, selectButton, replaceButton } };
		page.SetBinding(Page.TitleProperty, static (string item) => item);

		return page;
	}
}
