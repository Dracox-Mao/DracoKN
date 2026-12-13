// AAROS webview 外壳 — 最小 GTK3 + WebKit2GTK 全屏窗口
// 用途: 作为 kiosk 模式的真实浏览器前端，验证 HTML 终端在图形会话中的渲染效果
#include <gtk/gtk.h>
#include <webkit2/webkit2.h>

static void on_load_changed(WebKitWebView *view, WebKitLoadEvent ev, gpointer data) {
    (void)view; (void)data;
    if (ev == WEBKIT_LOAD_FINISHED)
        g_print("[aaros-webview] page loaded\n");
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);

    const char *url = (argc > 1) ? argv[1] : "file:///boot/aaros.html";

    GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_decorated(GTK_WINDOW(win), FALSE);
    gtk_window_fullscreen(GTK_WINDOW(win));
    gtk_window_set_title(GTK_WINDOW(win), "AAROS");

    WebKitWebView *view = WEBKIT_WEB_VIEW(webkit_web_view_new());
    g_signal_connect(view, "load-changed", G_CALLBACK(on_load_changed), NULL);
    gtk_container_add(GTK_CONTAINER(win), GTK_WIDGET(view));

    gtk_widget_show_all(win);
    webkit_web_view_load_uri(view, url);

    g_signal_connect(win, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    gtk_main();
    return 0;
}
