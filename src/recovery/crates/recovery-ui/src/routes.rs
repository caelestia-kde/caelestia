use iced::Element;

use crate::app::{Message, RecoveryApp};
use crate::components::icons::IconKind;
use crate::views;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Tab {
    Home,
    Logs,
    Doctor,
    System,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Route {
    Home,
    Logs,
    Doctor,
    DoctorArea(String),
    System,
}

pub struct PageSpec {
    pub tab: Tab,
    pub icon: IconKind,
    pub title: &'static str,
    pub subtitle: &'static str,
}

pub const NAV_PAGES: &[PageSpec] = &[
    PageSpec {
        tab: Tab::Home,
        icon: IconKind::Home,
        title: "Home",
        subtitle: "Shell status and quick overview",
    },
    PageSpec {
        tab: Tab::Logs,
        icon: IconKind::Logs,
        title: "Logs",
        subtitle: "Journal entries, filters, and raw view",
    },
    PageSpec {
        tab: Tab::Doctor,
        icon: IconKind::Doctor,
        title: "Doctor",
        subtitle: "Health checks, fixes, and diagnostics",
    },
    PageSpec {
        tab: Tab::System,
        icon: IconKind::System,
        title: "System",
        subtitle: "Service controls, updates, and support",
    },
];

impl From<Tab> for Route {
    fn from(tab: Tab) -> Self {
        match tab {
            Tab::Home => Self::Home,
            Tab::Logs => Self::Logs,
            Tab::Doctor => Self::Doctor,
            Tab::System => Self::System,
        }
    }
}

impl Route {
    #[must_use]
    pub const fn top_level(&self) -> Tab {
        match self {
            Self::Home => Tab::Home,
            Self::Logs => Tab::Logs,
            Self::Doctor | Self::DoctorArea(_) => Tab::Doctor,
            Self::System => Tab::System,
        }
    }

    #[must_use]
    pub fn parent(&self) -> Option<Self> {
        match self {
            Self::DoctorArea(_) => Some(Self::Doctor),
            Self::Home | Self::Logs | Self::Doctor | Self::System => None,
        }
    }

    pub fn view<'a>(&'a self, app: &'a RecoveryApp) -> Element<'a, Message> {
        match self {
            Self::Home => views::home::view(app),
            Self::Logs => views::logs::view(app),
            Self::Doctor => views::doctor::view(app),
            Self::DoctorArea(area) => views::doctor::area_view(app, area),
            Self::System => views::system::view(app),
        }
    }
}

#[cfg(test)]
mod tests {
    use std::collections::HashSet;

    use super::*;

    #[test]
    fn nav_pages_cover_all_tabs_uniquely() {
        let tabs: HashSet<Tab> = NAV_PAGES.iter().map(|p| p.tab).collect();
        let titles: HashSet<&str> = NAV_PAGES.iter().map(|p| p.title).collect();
        assert_eq!(tabs.len(), 4);
        assert_eq!(titles.len(), NAV_PAGES.len());
        for tab in [Tab::Home, Tab::Logs, Tab::Doctor, Tab::System] {
            assert!(tabs.contains(&tab));
            assert_eq!(Route::from(tab).top_level(), tab);
            assert!(Route::from(tab).parent().is_none());
        }
    }

    #[test]
    fn doctor_area_subpage_resolves_parent_and_top_level() {
        let sub = Route::DoctorArea("Startup".into());
        assert_eq!(sub.top_level(), Tab::Doctor);
        assert_eq!(sub.parent(), Some(Route::Doctor));
    }
}
