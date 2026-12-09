import Foundation
import GnoixPluginKit

// 模块注册器：把 Antunes 登记到宿主的 ModuleRegistry。
//
// 对照官方插件的符号：MusicModuleRegistrar 实现 GnoixModuleRegistrar，
// 提供 registrationOrder 与 register(routing: GnoixHostRouting)。
// register(routing:) 是给宿主启动流程（GnoixModuleBootstrap）用的；
// 插件加载路径走无参的 registerModule()，路由由宿主事后经
// GnoixRouterAccess.router 注入，不在这里等它。
@MainActor
public enum AntunesModuleRegistrar: GnoixModuleRegistrar {

    public static var registrationOrder: Int { 30 }

    public static func register(routing: GnoixHostRouting) {
        GnoixRouterAccess.router = routing
        registerModule()
    }

    /// 向 ModuleRegistry 登记一次。重复调用是无害的（ModuleRegistry 按 id 覆盖），
    /// 但入口只应在加载时调一次。
    public static func registerModule() {
        ModuleRegistry.shared.register(
            RegisteredModule(
                descriptor: AntunesModule.descriptor,
                capabilities: AntunesModule.capabilities,
                makeModule: { AntunesModule() }
            )
        )
    }
}
