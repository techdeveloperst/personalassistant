// Permission Centre service.
//
// The canonical implementation lives in the App Access feature because
// both App Access and Permission Centre need the same Android permission
// definitions and platform gateway.
//
// This export keeps one source of truth and prevents duplicate permission
// checking, requesting, settings navigation, and status persistence logic.

export '../../app_access/services/app_permission_service.dart'
    show
    AppPermissionService,
    AppPermissionServiceResult,
    AppPermissionServiceStatus,
    AppPermissionPlatformResult,
    AppPermissionDataSource,
    AppPermissionPlatformGateway;
