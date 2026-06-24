// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {BilletChain} from "../src/BilletChain.sol";
import {MockOracle} from "./MockOracle.sol";

contract BilletChainTest is Test {
    BilletChain billetChain;
    MockOracle oracle;

    address alice = address(0xA11CE);
    address organizer = address(0xBEEF);
    address bob = address(0xB0B);
    address charlie = address(0xC0FFEE);

    event TicketBought(address indexed buyer, uint256 indexed tokenId, uint256 price);

    function setUp() public {
        vm.warp(1_000_000);

        oracle = new MockOracle();
        oracle.setRate(5e14, block.timestamp); // 1 euro = 0.0005 ETH

        billetChain = new BilletChain(2, 50, address(oracle), 1 days, organizer);
    }

    function testBuyTicketMintNftToBuyer() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);

        uint256 tokenId = billetChain.buyTicket{value: price}();

        assertEq(tokenId, 1);
        assertEq(billetChain.ownerOf(1), alice);
        assertEq(billetChain.nextTicketId(), 2);
        assertEq(billetChain.initialPurchasePrice(1), price);
    }

    function testCannotBuyWhenSoldOut() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        billetChain.buyTicket{value: price}();

        vm.deal(bob, price);
        vm.prank(bob);
        billetChain.buyTicket{value: price}();

        vm.deal(charlie, price);
        vm.prank(charlie);
        vm.expectRevert("Sold out");
        billetChain.buyTicket{value: price}();
    }

    function testCannotBuyWithIncorrectPayment() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price - 1);
        vm.prank(alice);

        vm.expectRevert("Incorrect payment");
        billetChain.buyTicket{value: price - 1}();
    }

    function testCannotBuyWithInvalidOracleRate() public {
        oracle.setRate(0, block.timestamp);

        vm.deal(alice, 1 ether);
        vm.prank(alice);

        vm.expectRevert("Invalid oracle rate");
        billetChain.buyTicket{value: 1 ether}();
    }

    function testCannotBuyWithStaleOracleRate() public {
        oracle.setRate(5e14, block.timestamp - 2 days);

        uint256 price = 50 * 5e14;

        vm.deal(alice, price);
        vm.prank(alice);

        vm.expectRevert("Stale oracle rate");
        billetChain.buyTicket{value: price}();
    }

    function testOrganizerCanWithdrawInitialSaleFunds() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        billetChain.buyTicket{value: price}();

        assertEq(billetChain.pendingWithdrawals(organizer), price);

        vm.prank(organizer);
        billetChain.withdraw();

        assertEq(organizer.balance, price);
        assertEq(billetChain.pendingWithdrawals(organizer), 0);
    }

    function testCannotWithdrawIfNothingToWithdraw() public {
        vm.prank(alice);
        vm.expectRevert("Nothing to withdraw");
        billetChain.withdraw();
    }

    function testAliceCannotWithdrawOrganizerFunds() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        billetChain.buyTicket{value: price}();

        assertEq(billetChain.pendingWithdrawals(organizer), price);
        assertEq(billetChain.pendingWithdrawals(alice), 0);

        vm.prank(alice);
        vm.expectRevert("Nothing to withdraw");
        billetChain.withdraw();

        assertEq(billetChain.pendingWithdrawals(organizer), price);
    }

    function testOwnerCanListTicket() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        uint256 resalePrice = (price * 110) / 100;

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId);
        billetChain.listTicket(tokenId, resalePrice);
        vm.stopPrank();

        (address seller, uint256 listedPrice) = billetChain.listings(tokenId);

        assertEq(seller, alice);
        assertEq(listedPrice, resalePrice);
    }

    function testCannotListTicketAbove110Percent() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        uint256 tooHighPrice = ((price * 110) / 100) + 1;

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId);

        vm.expectRevert("Resale price too high");
        billetChain.listTicket(tokenId, tooHighPrice);

        vm.stopPrank();
    }

    function testOnlyOwnerCanListTicket() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        vm.prank(bob);
        vm.expectRevert("Not ticket owner");
        billetChain.listTicket(tokenId, price);
    }

    function testCannotListTicketWithoutApproval() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        vm.prank(alice);
        vm.expectRevert("Contract not approved");
        billetChain.listTicket(tokenId, price);
    }

    function testCanBuyResaleTicket() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        uint256 resalePrice = price;

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId);
        billetChain.listTicket(tokenId, resalePrice);
        vm.stopPrank();

        vm.deal(bob, resalePrice);
        vm.prank(bob);
        billetChain.buyResaleTicket{value: resalePrice}(tokenId);

        assertEq(billetChain.ownerOf(tokenId), bob);
        assertEq(billetChain.pendingWithdrawals(alice), resalePrice);

        (, uint256 listedPrice) = billetChain.listings(tokenId);
        assertEq(listedPrice, 0);
    }

    function testCannotBuyTicketNotForSale() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        vm.deal(bob, price);
        vm.prank(bob);

        vm.expectRevert("Ticket not for sale");
        billetChain.buyResaleTicket{value: price}(tokenId);
    }

    function testCannotBuyResaleTicketWithIncorrectPayment() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId);
        billetChain.listTicket(tokenId, price);
        vm.stopPrank();

        vm.deal(bob, price - 1);
        vm.prank(bob);

        vm.expectRevert("Incorrect payment");
        billetChain.buyResaleTicket{value: price - 1}(tokenId);
    }

    function testCountTicketsOnSale() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId1 = billetChain.buyTicket{value: price}();

        vm.deal(bob, price);
        vm.prank(bob);
        uint256 tokenId2 = billetChain.buyTicket{value: price}();

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId1);
        billetChain.listTicket(tokenId1, price);
        vm.stopPrank();

        uint256[] memory tokenIds = new uint256[](2);
        tokenIds[0] = tokenId1;
        tokenIds[1] = tokenId2;

        uint256 count = billetChain.countTicketsOnSale(tokenIds);

        assertEq(count, 1);
    }

    function testBuyTicketEmitsEvent() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);

        vm.expectEmit(true, true, false, true);
        emit TicketBought(alice, 1, price);

        vm.prank(alice);
        billetChain.buyTicket{value: price}();
    }

    function testSellerCanWithdrawAfterResale() public {
        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId);
        billetChain.listTicket(tokenId, price);
        vm.stopPrank();

        vm.deal(bob, price);
        vm.prank(bob);
        billetChain.buyResaleTicket{value: price}(tokenId);

        assertEq(billetChain.pendingWithdrawals(alice), price);

        vm.prank(alice);
        billetChain.withdraw();

        assertEq(alice.balance, price);
        assertEq(billetChain.pendingWithdrawals(alice), 0);
    }

    function testFuzzCannotListAbove110Percent(uint256 extra) public {
        vm.assume(extra > 0 && extra < 100 ether);

        uint256 price = billetChain.getTicketPriceWei();

        vm.deal(alice, price);
        vm.prank(alice);
        uint256 tokenId = billetChain.buyTicket{value: price}();

        uint256 maxResalePrice = (price * 110) / 100;
        uint256 tooHighPrice = maxResalePrice + extra;

        vm.startPrank(alice);
        billetChain.approve(address(billetChain), tokenId);

        vm.expectRevert("Resale price too high");
        billetChain.listTicket(tokenId, tooHighPrice);

        vm.stopPrank();
    }
}
